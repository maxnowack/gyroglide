# Run inside FreeCAD (open -n -a FreeCAD --args render_cad.py): builds a bracket and saves FreeCAD viewport renders for the store screenshots.
import os, FreeCAD, FreeCADGui, Part
from FreeCAD import Vector
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "source", "cad")
doc = FreeCAD.newDocument("Bracket")
base = Part.makeBox(80, 50, 8)
base = base.makeFillet(6, [e for e in base.Edges if abs(e.Length - 8) < 1e-6])
wall = Part.makeBox(12, 50, 50, Vector(0, 0, 0))
body = base.fuse(wall)
bore = Part.makeCylinder(11, 20, Vector(-4, 25, 32), Vector(1, 0, 0))
body = body.cut(bore)
for x, y in ((40, 13), (40, 37), (64, 13), (64, 37)):
    body = body.cut(Part.makeCylinder(4, 20, Vector(x, y, -5)))
rib = Part.makePolygon([Vector(12, 22, 8), Vector(60, 22, 8), Vector(12, 22, 44), Vector(12, 22, 8)])
rib = Part.Face(rib).extrude(Vector(0, 6, 0))
body = body.fuse(rib).removeSplitter()
obj = doc.addObject("Part::Feature", "Bracket")
obj.Shape = body
doc.recompute()
vo = obj.ViewObject
vo.ShapeColor = (0.55, 0.62, 0.72)
vo.LineColor = (0.15, 0.17, 0.2)
view = FreeCADGui.ActiveDocument.ActiveView
try:
    view.setAxisCross(False)
except Exception:
    pass
for name, fn in (("iso", view.viewIsometric), ("front", view.viewFront), ("top", view.viewTop), ("right", view.viewRight)):
    fn()
    view.fitAll()
    view.saveImage(os.path.join(OUT, name + ".png"), 2400, 1600, "#F4F6F9")
FreeCADGui.getMainWindow().close()
