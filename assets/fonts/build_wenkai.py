from pathlib import Path
import subprocess
import sys
from fontTools.ttLib import TTFont
from fontTools import subset

if len(sys.argv) != 2:
    sys.exit("Usage: python3 assets/fonts/build_wenkai.py /path/to/LXGWWenKai-Regular.ttf")

target = Path("assets/fonts/lxgw_wenkai.ttf")
chars = set(TTFont(target).getBestCmap())
chars.update(range(32, 127))
paths = subprocess.check_output(["git", "ls-files", "-z", "*.gd", "*.tscn", "*.tres", "*.json", "*.csv"]).decode().split("\0")
for name in paths:
    if not name or not Path(name).is_file() or name.startswith(("addons/", "tests/manual/gameplay/")):
        continue
    for line in Path(name).read_text(encoding="utf-8").splitlines():
        if not line.lstrip().startswith("#"):
            chars.update(ord(c) for c in line if ord(c) > 127)

font = TTFont(sys.argv[1], recalcTimestamp=False)
options = subset.Options()
options.layout_features = ["*"]
options.name_IDs = ["*"]
subsetter = subset.Subsetter(options)
subsetter.populate(unicodes=chars)
subsetter.subset(font)
missing = chars.difference(font.getBestCmap())
if missing:
    sys.exit("缺字 " + "".join(map(chr, sorted(missing))))
font.save(target)
print(len(chars), target.stat().st_size)
