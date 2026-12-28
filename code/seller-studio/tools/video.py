"""사진을 움직이는 장면으로 만든다(LTX-Video 2B). 사진이 두 장이면 첫 사진에서 다음 사진으로 변한다. 이 맥 안에서만 실행한다.

사용법: python video.py 모델폴더 작업파일.json
작업파일: [{"prompt": 영어 설명, "images": [사진 경로 1~2개], "width": 가로, "height": 세로, "frames": 8의 배수+1, "fps": 1초의 장 수, "seed": 숫자, "out": 저장 폴더}]
다 만들면 저장 폴더에 0000.jpg, 0001.jpg …와 done을 남긴다. 만들지 못하면 fail을 남긴다.
"""
import gc
import json
import os
import sys
import time
from pathlib import Path

os.environ["HF_HUB_OFFLINE"] = "1"

import torch
from diffusers import AutoencoderKLLTXVideo, FlowMatchEulerDiscreteScheduler, LTXConditionPipeline, LTXVideoTransformer3DModel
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


def encode(texts, tokenizer, file):
    """설명을 읽는다(T5). 모델이 커서 한 층씩만 메모리에 올렸다 내린다."""
    reader = {t.name: t for t in GGUFReader(file).tensors}

    def load(name):
        t = reader[name]
        return torch.from_numpy(dequantize(t.data, t.tensor_type).copy()).to(DEVICE, torch.float32)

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


def main():
    root, jobs = Path(sys.argv[1]), json.loads(Path(sys.argv[2]).read_text(encoding="utf-8"))
    start = time.time()

    def log(text):
        print(f"{time.time() - start:.0f}초 {text}", file=sys.stderr, flush=True)

    weights = str(next((root / "model").glob("*.safetensors")))
    with torch.no_grad():
        tokenizer = T5TokenizerFast.from_pretrained(root / "model/tokenizer")
        texts, masks = encode([job["prompt"] for job in jobs], tokenizer, next((root / "text").glob("*.gguf")))
    clear()
    log("설명 읽음")
    kind = torch.bfloat16
    transformer = LTXVideoTransformer3DModel.from_single_file(weights, config=str(root / "config"), subfolder="transformer", torch_dtype=kind)
    vae = AutoencoderKLLTXVideo.from_single_file(weights, config=str(root / "config"), subfolder="vae", torch_dtype=kind)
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
                prompt_embeds=texts[i:i + 1].to(DEVICE, kind), prompt_attention_mask=masks[i:i + 1].to(DEVICE),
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
