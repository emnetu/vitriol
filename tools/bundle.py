"""Join the page, its styles, scripts, shaders and the compiled module into one file."""
import base64, json, pathlib, sys

root = pathlib.Path(__file__).resolve().parent.parent
web = root / "web"
wasm = pathlib.Path(sys.argv[1])
out = pathlib.Path(sys.argv[2])
fonts = {p.stem: base64.b64encode(p.read_bytes()).decode() for p in sorted((web / "fonts").glob("*.woff2"))} if (web / "fonts").is_dir() else {}
style = (web / "style.css").read_text()
for name, data in fonts.items():
    style = style.replace(f"url({name})", f"url(data:font/woff2;base64,{data})")
data = {"wasm": base64.b64encode(wasm.read_bytes()).decode(),
        "wgsl": {n: (web / f"{n}.wgsl").read_text() for n in ("common", "maps", "scene", "post")}}
script = "\n".join((web / n).read_text() for n in ("core.js", "gpu.js", "audio.js", "main.js") if (web / n).exists())
page = (web / "index.html").read_text()
for key, text in (("style", style), ("data", "const DATA = " + json.dumps(data).replace("</", "<\\/") + ";"), ("script", script)):
    page = page.replace("/*{{" + key + "}}*/", text)
out.parent.mkdir(exist_ok=True)
out.write_text(page)
print(f"{out}  {len(page) // 1024} KB")
