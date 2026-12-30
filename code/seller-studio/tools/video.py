"""사진을 움직이는 장면으로 만든다(LTX-Video 2B). 사진이 두 장이면 첫 사진에서 다음 사진으로 변한다. 이 맥 안에서만 실행한다.

사용법: python video.py 모델폴더 작업파일.json
작업파일: [{"prompt": 영어 설명, "images": [사진 경로 1~2개], "width": 가로, "height": 세로, "frames": 8의 배수+1, "fps": 1초의 장 수, "seed": 숫자, "out": 저장 폴더}]
다 만들면 저장 폴더에 0000.jpg, 0001.jpg …와 done을 남긴다. 만들지 못하면 fail을 남긴다.
"""
import gc
import hashlib
import json
import os
import sys
import time
from pathlib import Path

os.environ["HF_HUB_OFFLINE"] = "1"

import numpy as np
import torch
import torch.nn.functional as F
from diffusers import AutoencoderKLLTXVideo, FlowMatchEulerDiscreteScheduler, LTXConditionPipeline, LTXVideoTransformer3DModel
from diffusers.models.autoencoders.autoencoder_kl_ltx import LTXVideoCausalConv3d
from diffusers.pipelines.ltx.pipeline_ltx_condition import LTXVideoCondition
from gguf import GGUFReader
from gguf.quants import dequantize
from PIL import Image, ImageOps
from transformers import T5TokenizerFast

DEVICE = "mps"
# 모델을 만든 곳이 정한 단계는 7개다. 4개로 줄이면 비슷한 그림이 더 빨리 나온다.
FULL = [1000, 993.75, 987.5, 981.25, 975, 909.4, 725]
KEEP = {4: [0, 3, 5, 6], 5: [0, 2, 3, 5, 6], 6: [0, 2, 3, 4, 5, 6], 7: range(7)}
STEPS = [FULL[i] for i in KEEP[int(os.environ.get("VIDEO_STEPS", "4"))]]
WORDS = 128
# 읽은 설명을 저장해 두는 최대 수. 하나에 1MB쯤이다.
KEPT = 200
# M1과 M2는 bfloat16을 흉내 내서 계산하므로 느리다. float16은 결과가 거의 같고 한 단계가 40%쯤 빠르다.
KIND = torch.float16


def unpack(t):
    """줄여 저장한 값(Q4_K, Q6_K)을 GPU에서 푼다. CPU에서 풀면 설명을 읽는 시간의 대부분이 여기에 든다."""
    if t.tensor_type.name == "Q6_K":
        data = np.array(t.data).reshape(-1, 210)
        size = torch.from_numpy(data[:, 208:].copy().view(np.float16).astype(np.float32)).to(DEVICE)
        scale = torch.from_numpy(data[:, 192:208].copy().view(np.int8).astype(np.float32)).to(DEVICE) * size
        raw = torch.from_numpy(data[:, :192]).to(DEVICE)
        n = raw.shape[0]
        low, high = raw[:, :128].reshape(n, 2, 64), raw[:, 128:].reshape(n, 2, 32)
        low = torch.cat([low & 15, low >> 4], -1).reshape(n, 256)
        high = torch.stack([(high >> k) & 3 for k in (0, 2, 4, 6)], 2).reshape(n, 256)
        q = (low | (high << 4)).float().reshape(n, 16, 16) - 32
        return (q * scale[..., None]).reshape(t.data.shape[0], -1)
    if t.tensor_type.name != "Q4_K":
        return torch.from_numpy(dequantize(t.data, t.tensor_type).copy()).to(DEVICE, torch.float32)
    raw = torch.from_numpy(np.array(t.data).reshape(-1, 144)).to(DEVICE)
    n = raw.shape[0]
    size = torch.from_numpy(np.array(t.data).reshape(-1, 144)[:, :4].copy().view(np.float16).astype(np.float32)).to(DEVICE)
    a, b, c = raw[:, 4:8], raw[:, 8:12], raw[:, 12:16]
    scale = torch.cat([a & 63, (c & 15) | ((a >> 2) & 48)], -1).float() * size[:, :1]
    low = torch.cat([b & 63, (c >> 4) | ((b >> 2) & 48)], -1).float() * size[:, 1:]
    q = raw[:, 16:].reshape(n, 4, 1, 32)
    q = torch.cat([q & 15, q >> 4], 2).reshape(n, 8, 32).float()
    return (q * scale[..., None] - low[..., None]).reshape(t.data.shape[0], -1)


def flat_conv(self, x):
    """세로·가로·시간을 한꺼번에 훑는 계산을 시간별 2차원 계산 세 번으로 나눈다. 결과는 같고 맥에서 두 배쯤 빠르다."""
    conv = self.conv
    before = (2, 0) if self.is_causal else (1, 1)
    if self.kernel_size != (3, 3, 3) or set(conv.stride) != {1} or set(conv.dilation) != {1} or conv.groups != 1 or conv.padding_mode != "zeros" or x.shape[0] != 1:
        return CONV(self, x)
    x = torch.cat([x[:, :, :1]] * before[0] + [x] + [x[:, :, -1:]] * before[1], 2)[0].transpose(0, 1)
    w = conv.weight
    y = F.conv2d(x[:-2], w[:, :, 0], conv.bias, padding=1)
    y += F.conv2d(x[1:-1], w[:, :, 1], padding=1)
    y += F.conv2d(x[2:], w[:, :, 2], padding=1)
    return y.transpose(0, 1)[None]


CONV, LTXVideoCausalConv3d.forward = LTXVideoCausalConv3d.forward, flat_conv


def encode(texts, tokenizer, file):
    """설명을 읽는다(T5). 모델이 커서 한 층씩만 메모리에 올렸다 내린다."""
    reader = {t.name: t for t in GGUFReader(file).tensors}

    def load(name):
        return unpack(reader[name])

    def norm(x, weight):
        return x * torch.rsqrt(x.pow(2).mean(-1, keepdim=True) + 1e-6) * weight

    batch = tokenizer(texts, padding="max_length", max_length=WORDS, truncation=True, return_tensors="pt")
    ids, mask = batch.input_ids, batch.attention_mask
    table = reader["token_embd.weight"]
    x = torch.stack([torch.from_numpy(dequantize(table.data[row.numpy()], table.tensor_type).copy()) for row in ids]).to(DEVICE)
    hide = (1 - mask[:, None, None, :].to(DEVICE, torch.float32)) * -1e9
    # 낱말 사이 거리: 32칸, 최대 128
    place = torch.arange(WORDS)
    gap = place[None, :] - place[:, None]
    far = gap.abs()
    log = 8 + (torch.log(far.clamp(min=1).float() / 8) / torch.log(torch.tensor(16.0)) * 8).long()
    bucket = (gap > 0).long() * 16 + torch.where(far < 8, far, log.clamp(max=15))
    bias = load("enc.blk.0.attn_rel_b.weight")[bucket.to(DEVICE)].permute(2, 0, 1)[None]
    n, heads = len(texts), 64
    for i in range(24):
        b = f"enc.blk.{i}."
        h = norm(x, load(b + "attn_norm.weight"))
        q, k, v = (torch.nn.functional.linear(h, load(b + f"attn_{c}.weight")).view(n, WORDS, heads, -1).transpose(1, 2) for c in "qkv")
        score = torch.softmax(q @ k.transpose(-1, -2) + bias + hide, dim=-1)
        x = x + torch.nn.functional.linear((score @ v).transpose(1, 2).reshape(n, WORDS, -1), load(b + "attn_o.weight"))
        h = norm(x, load(b + "ffn_norm.weight"))
        h = torch.nn.functional.gelu(torch.nn.functional.linear(h, load(b + "ffn_gate.weight")), approximate="tanh") * torch.nn.functional.linear(h, load(b + "ffn_up.weight"))
        x = x + torch.nn.functional.linear(h, load(b + "ffn_down.weight"))
        torch.mps.synchronize()
    x = norm(x, load("enc.output_norm.weight"))
    return x.cpu(), mask.bool()


def clear():
    gc.collect()
    torch.mps.empty_cache()


def read(prompts, tokenizer, path):
    """전에 읽은 설명은 저장한 값을 다시 쓴다. 손을 멈춰 두는 장면처럼 같은 설명이 자주 나오고, 모두 저장돼 있으면 큰 언어 모델을 읽지 않는다."""
    kept = path.parent / "kept"
    kept.mkdir(exist_ok=True)
    files = {p: kept / (hashlib.sha256(f"{path.name}|{path.stat().st_size}|{WORDS}|{p}".encode()).hexdigest()[:32] + ".pt") for p in prompts}

    def load(p):
        try:
            made = torch.load(files[p], weights_only=True)
            files[p].touch()
            return made
        except Exception:  # 없거나 저장하다 만 파일은 다시 읽는다.
            return None

    known = {p: load(p) for p in files}
    new = [p for p in files if known[p] is None]
    if new:
        for p, text, mask in zip(new, *encode(new, tokenizer, path)):
            known[p] = (text.to(torch.float16, copy=True).cpu(), mask.clone().cpu())
            part = files[p].with_suffix(f".{os.getpid()}")
            torch.save(known[p], part)
            part.rename(files[p])
        for old in sorted(kept.glob("*.pt"), key=lambda f: f.stat().st_mtime)[:-KEPT]:
            old.unlink(missing_ok=True)
    return torch.stack([known[p][0] for p in prompts]), torch.stack([known[p][1] for p in prompts])


def main():
    root, jobs = Path(sys.argv[1]), json.loads(Path(sys.argv[2]).read_text(encoding="utf-8"))
    start = time.time()

    def log(text):
        print(f"{time.time() - start:.0f}초 {text}", file=sys.stderr, flush=True)

    weights = str(next((root / "model").glob("*.safetensors")))
    with torch.no_grad():
        tokenizer = T5TokenizerFast.from_pretrained(root / "model/tokenizer")
        texts, masks = read([job["prompt"] for job in jobs], tokenizer, next((root / "text").glob("*.gguf")))
    clear()
    log("설명 읽음")
    transformer = LTXVideoTransformer3DModel.from_single_file(weights, config=str(root / "config"), subfolder="transformer", torch_dtype=KIND)
    vae = AutoencoderKLLTXVideo.from_single_file(weights, config=str(root / "config"), subfolder="vae", torch_dtype=KIND)
    scheduler = FlowMatchEulerDiscreteScheduler.from_pretrained(root / "config/scheduler")
    pipe = LTXConditionPipeline(scheduler=scheduler, vae=vae, text_encoder=None, tokenizer=None, transformer=transformer).to(DEVICE)
    vae.enable_tiling()
    pipe.set_progress_bar_config(disable=True)
    log("모델 읽음")
    parent = os.getppid()
    for i, job in enumerate(jobs):
        # 앱이 갑자기 꺼지면 함께 끝난다.
        if os.getppid() != parent:
            return
        out = Path(job["out"])
        out.mkdir(parents=True, exist_ok=True)
        try:
            size = (job["width"], job["height"])
            pictures = [ImageOps.fit(Image.open(p).convert("RGB"), size, Image.LANCZOS) for p in job["images"]]
            ends = [0] if len(pictures) == 1 else [0, job["frames"] - 1]
            frames = pipe(
                conditions=[LTXVideoCondition(image=p, frame_index=n) for p, n in zip(pictures, ends)],
                prompt_embeds=texts[i:i + 1].to(DEVICE, KIND), prompt_attention_mask=masks[i:i + 1].to(DEVICE),
                width=size[0], height=size[1], num_frames=job["frames"], frame_rate=job["fps"], timesteps=STEPS, num_inference_steps=len(STEPS),
                guidance_scale=1.0, decode_timestep=0.05, decode_noise_scale=0.025, image_cond_noise_scale=0.0,
                generator=torch.Generator("cpu").manual_seed(job["seed"]),
            ).frames[0]
            for n, frame in enumerate(frames):
                frame.save(out / f"{n:04d}.jpg", quality=93)
            (out / "done").touch()
        except Exception as error:
            (out / "fail").write_text(str(error), encoding="utf-8")
            log(f"실패 {error!r}")
        clear()
        log(f"{i + 1}번 끝")


main()
