"""Build the single-file Windows release from a checkout. Python 3.9+, no dependencies."""
from pathlib import Path
import hashlib
import sys

root = Path(__file__).resolve().parent
out = Path(sys.argv[1]) if len(sys.argv) > 1 else root / "dist"
out.mkdir(exist_ok=True, parents=True)

def read(name):
    return (root / name).read_text(encoding="utf-8-sig")

source = read("Install-Win10Workbench.ps1")
core = read("Aurora.Core.ps1")
start = core.index("function Get-ProfileFiles")
end = core.index("function Write-AtomicBytes")
files = ["Aurora.settings.json", "Aurora.toolbar.yml", "themes/aurora-glass/metadata.yml",
         "themes/aurora-glass/styles/toolbar.css", "themes/aurora-glass/styles/dock.css"]
embedded = "function Get-ProfileFiles {\n    return [ordered]@{\n"
for name in files:
    data = read(name)
    if any(line.startswith("'@") for line in data.splitlines()):
        raise ValueError(f"Invalid PowerShell here-string in {name}")
    embedded += f"        '{name}' = @'\n{data}\n'@\n"
embedded += "    }\n}\n\n"
for old, new in [("[string]$Mode = 'Preview'", "[string]$Mode = 'Apply'"),
                 ("[string]$Profile = 'Workshop'", "[string]$Profile = 'Aurora'"),
                 (". (Join-Path $PSScriptRoot 'Aurora.Core.ps1')", embedded + core[end:])]:
    if source.count(old) != 1:
        raise ValueError(f"Missing or ambiguous source marker: {old}")
    source = source.replace(old, new)
asset = source.replace("\n", "\r\n").encode("utf-8-sig")
(out / "Install-Aurora.ps1").write_bytes(asset)
print(hashlib.sha256(asset).hexdigest(), " Install-Aurora.ps1")
