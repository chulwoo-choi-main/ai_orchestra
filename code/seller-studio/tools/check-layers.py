"""아래쪽 폴더가 위쪽 폴더의 코드를 부르지 않는지 확인한다. ./test.sh가 실행한다."""
import re
import sys
from pathlib import Path

# 아래에서 위로. 같은 줄에 있는 폴더끼리도 서로 부르지 않는다.
LAYERS = [
    ["Support"], ["Model"], ["AI"], ["Cutout"], ["Writing"],
    ["Market", "Reference", "Images", "Shorts", "Detail"],
    ["App"], ["Setup"], ["Views"], ["Start"],
]
RANK = {folder: i for i, row in enumerate(LAYERS) for folder in row}
NAMED = re.compile(r"^(?!.*\b(?:private|fileprivate)\b)(?:@\w+\s+)*(?:(?:final|indirect)\s+)*(?:class|struct|enum|protocol|actor|typealias|func|let|var)\s+(\w+)", re.M)


def code(path):
    """주석과 글을 뺀 코드. 글 안에 넣은 \\( ) 속의 코드는 남긴다."""
    text = re.sub(r"(?m)^\s*//.*$|\s//\s.*$", "", path.read_text())
    return re.sub(r'"(?:[^"\\\n]|\\.)*"', lambda m: " ".join(re.findall(r"\\\((.*?)\)", m[0])), text)


def main():
    root = Path(__file__).resolve().parent.parent / "Sources"
    files = {path: code(path) for path in sorted(root.rglob("*.swift"))}
    folder = {path: path.relative_to(root).parts[0] for path in files}
    unknown = sorted(set(folder.values()) - set(RANK))
    if unknown:
        sys.exit(f"실패: tools/check-layers.py의 LAYERS에 없는 폴더: {', '.join(unknown)}")
    homes = {}
    for path, text in files.items():
        for name in NAMED.findall(text):
            homes.setdefault(name, set()).add(path)
    wrong = []
    for path, text in files.items():
        for name in sorted(set(re.findall(r"(?<![.\w])[A-Za-z_]\w*", text)) & set(homes)):
            # 같은 이름이 여러 곳에 있으면 어느 것인지 알 수 없으므로, 모두 위쪽일 때만 틀린 것으로 본다.
            if all(folder[home] != folder[path] and RANK[folder[home]] >= RANK[folder[path]] for home in homes[name]):
                wrong.append(f"  {path.relative_to(root)} → {name} ({', '.join(sorted(str(home.relative_to(root)) for home in homes[name]))})")
    if wrong:
        sys.exit("실패: 아래쪽 폴더가 위쪽 폴더를 불러요. 함께 쓰는 것은 아래쪽 폴더로 옮겨 주세요.\n" + "\n".join(wrong))
    print("통과: 폴더 순서")


if __name__ == "__main__":
    main()
