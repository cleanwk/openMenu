"""Test both launcher interfaces against a temporary macOS home and synthetic data."""
import json
import os
from pathlib import Path
import plistlib
import statistics
import subprocess
import sys
import tempfile
import time
import uuid

root = Path(__file__).resolve().parents[1]
installed = "/opt/homebrew/opt/openmenu/OpenMenu.app/Contents/MacOS/OpenMenu"
binary = Path(sys.argv[1] if len(sys.argv) > 1 else installed).resolve()
workflow = plistlib.loads((root / "integrations/alfred/info.plist").read_bytes())
script = workflow["objects"][0]["config"]["script"].replace(installed, str(binary))

with tempfile.TemporaryDirectory() as home:
    env = dict(os.environ, HOME=home, CFFIXED_USER_HOME=home)
    folder = Path(home) / "Library/Application Support/OpenMenu"
    folder.mkdir(parents=True)
    names = ["中文润色", "内容整理", "代码检查", "会议纪要"]
    entries = [
        dict(id=str(uuid.uuid4()).upper(), title=names[i % 4] + str(i),
             category="写作", kind="prompt", pinned=i == 4,
             content="  测试 ' \" 流光 🌸\n   `hello` $HOME\n")
        for i in range(1000)
    ]
    data = dict(entries=entries, categories=["写作"], version=1)
    (folder / "library.json").write_text(json.dumps(data, ensure_ascii=False))
    for launcher, command in [
        ("raycast", [str(binary), "--launcher", "raycast"]),
        ("alfred", ["/bin/bash", "-c", script, "om"]),
    ]:
        times = []
        for _ in range(12):
            start = time.monotonic()
            result = json.loads(subprocess.check_output(command + ["zwrs 920"], env=env))
            times.append((time.monotonic() - start) * 1000)
            rows = result["items"]
            if launcher == "alfred":
                assert [item["arg"] for item in rows[1:]] == ["new/prompt", "new/link", "manage"]
                rows = rows[:1]
            assert len(rows) == 1
            assert rows[0]["title"] == entries[920]["title"]
            value = rows[0]["content"] if launcher == "raycast" else rows[0]["text"]["copy"]
            assert value == entries[920]["content"]
        print(launcher, "1000 entries, 12 queries including process startup, median ms",
              round(statistics.median(times), 2))
