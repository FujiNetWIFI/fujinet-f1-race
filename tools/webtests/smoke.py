# The editor's smoke test: load, move a point, add one on the road, put a
# tree beside it, see the picture drawn, publish, come back by the edit
# link, save; then the viewer.
#   tools/webrig.py http://127.0.0.1:PORT/ tools/webtests/smoke.py out
wait("window.f1ready", 30)
assert js("return f1debug.done.error || ''") == "", js("return f1debug.done.error")
start = js("return f1debug.done.metres")
points = js("return f1debug.track.points.length")
shot("1-start")

# a place on the map in the canvas's own measure
def at(x, y):
    sx, sy = js("return f1debug.map.toScreen(arguments[0], arguments[1])", x, y)
    ratio = js("return devicePixelRatio")
    return sx / ratio, sy / ratio

# drag the fourth point outward: the lap grows
p = js("return f1debug.track.points[3]")
drag([at(p["x"], p["y"]), at(p["x"] + 60, p["y"] + 40), at(p["x"] + 150, p["y"] + 90)])
grown = js("return f1debug.done.metres")
assert grown > start, (start, grown)

# a click on the road between two points makes a new one
a, b = js("return f1debug.track.points[0]"), js("return f1debug.track.points[1]")
click(*at((a["x"] + b["x"]) / 2, (a["y"] + b["y"]) / 2))
assert js("return f1debug.track.points.length") == points + 1

# Delete takes the picked point away again
key("Delete")
assert js("return f1debug.track.points.length") == points

# a tree beside the road
items = js("return f1debug.track.items.length")
js("document.querySelector('[data-kind=tree]').click()")
click(*at((a["x"] + b["x"]) / 2, (a["y"] + b["y"]) / 2 + 30))
assert js("return f1debug.track.items.length") == items + 1
assert js("return f1debug.track.items[f1debug.track.items.length - 1].kind") == "tree"

# the picture: the renderer has drawn something that is not all one colour
wait("f1debug.screen.loaded && f1debug.screen.state", 10)
seen = js("""const c = document.getElementById('screen'), d = c.getContext('2d').getImageData(0, 0, c.width, c.height).data;
             const s = new Set(); for (let i = 0; i < d.length; i += 4 * 97) s.add(d[i] << 16 | d[i + 1] << 8 | d[i + 2]); return s.size;""")
assert seen > 8, seen
for name in ["zx", "h19", "vcs"]:
    if js("return [...document.getElementById('machine').options].some((o) => o.value === arguments[0])", name):
        js("const m = document.getElementById('machine'); m.value = arguments[0]; m.onchange();", name)
        import time
        time.sleep(0.6)
        shot("2-" + name)

# the car goes round on its own
first = js("return f1debug.screen.state.slice")
import time
time.sleep(1.5)
assert js("return f1debug.screen.state.slice") != first

# publish, and come back by the address
js("document.getElementById('name').value = 'RIG RING'; document.getElementById('name').oninput();")
js("document.getElementById('publish').click()")
wait("document.getElementById('told').textContent.includes('is in the library')", 10)
told = js("return document.getElementById('told').textContent")
assert "Circuit 100" in told, told
link = js("return location.href")
assert "#num=100&key=" in link, link
go(url + "view.html")
go(link)
wait("window.f1ready", 30)
assert js("return f1debug.track.name") == "RIG RING"
assert js("return document.getElementById('publish').textContent") == "Save circuit 100"
js("document.getElementById('theme').value = 'dusk'; document.getElementById('theme').onchange();")
js("document.getElementById('publish').click()")
wait("document.getElementById('told').textContent.includes('is in the library')", 10)
shot("3-saved")

# the viewer shows it
go(url + "view.html?num=100")
wait("window.f1ready", 30)
assert "RIG RING" in js("return document.getElementById('tracks').selectedOptions[0].textContent")
time.sleep(1)
shot("4-viewer")
print("the editor and the viewer: ok")
