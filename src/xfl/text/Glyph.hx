package xfl.text;

import haxe.io.BytesInput;
import xfl.XFLDocument;
import xfl.text.CFF;

@:access(xfl.text.Font)
@:access(xfl.text.FontData)
class Glyph {
	public var index:Int = 0;
	public var advance:Int = 0;
	public var leftSideBearing:Int = 0;
	public var xMin:Int = 0;
	public var yMin:Int = 0;
	public var xMax:Int = 0;
	public var yMax:Int = 0;
	public var contours:Array<Contour> = [];

	public function new() {}

	public static function parse(font:FontData, index:Int):Glyph {
		var glyph = new Glyph();
		glyph.index = index;
		glyph.advance = font.advanceWidths[index];
		glyph.leftSideBearing = font.leftSideBearings[index];

		if (font.isCFF) {
			if (font.cff != null)
				font.cff.run(index, new GlyphCFFSink(glyph));
			return glyph;
		}

		if (index + 1 >= font.loca.length)
			return glyph;

		var start = font.loca[index];
		var end = font.loca[index + 1];
		if (start == end)
			return glyph; // empty glyph (space)

		var bytes = font.font.bytes;
		var glyfBase = font.glyfOffset;

		if (glyfBase + end > bytes.length)
			throw 'Glyph $index: loca range past EOF (${glyfBase + end} > ${bytes.length})';

		// Whole-file input, absolute positions only. No window semantics.
		var input = new BytesInput(bytes);
		input.bigEndian = true;
		input.position = glyfBase + start;

		var numberOfContours = input.readInt16();
		glyph.xMin = input.readInt16();
		glyph.yMin = input.readInt16();
		glyph.xMax = input.readInt16();
		glyph.yMax = input.readInt16();

		if (numberOfContours >= 0) {
			glyph.parseSimple(input, numberOfContours);
		} else {
			glyph.parseComposite(font, input);
		}

		return glyph;
	}

	// ------------------------------------------------------------------
	// Simple glyph
	// ------------------------------------------------------------------

	private function parseSimple(input:BytesInput, numberOfContours:Int):Void {
		if (numberOfContours == 0)
			return;

		// endPtsOfContours: array of UInt16, one per contour.
		var endPts = new Array<Int>();
		for (i in 0...numberOfContours) {
			endPts.push(input.readUInt16());
		}
		var numPoints = endPts[numberOfContours - 1] + 1;

		// Skip hinting instructions.
		var instructionLength = input.readUInt16();
		if (instructionLength > 0)
			input.position += instructionLength;

		// ---- Flags (run-length encoded) ----
		var flags = new Array<Int>();
		var flagCount = 0;
		while (flagCount < numPoints) {
			var f = input.readByte();
			flags.push(f);
			flagCount++;
			if ((f & 0x08) != 0) {
				var repeat = input.readByte();
				for (j in 0...repeat) {
					flags.push(f);
					flagCount++;
				}
			}
		}

		// ---- X coordinates (delta encoded) ----
		var xs = new Array<Float>();
		var x = 0.0;
		for (f in flags) {
			if ((f & 0x02) != 0) {
				// X_SHORT_VECTOR: 1-byte magnitude
				var d = input.readByte();
				x += (f & 0x10) != 0 ? d : -d;
			} else if ((f & 0x10) == 0) {
				// 2-byte signed delta
				x += input.readInt16();
			}
			// else: X_IS_SAME, delta is 0, no bytes consumed.
			xs.push(x);
		}

		// ---- Y coordinates (delta encoded) ----
		var ys = new Array<Float>();
		var y = 0.0;
		for (f in flags) {
			if ((f & 0x04) != 0) {
				var d = input.readByte();
				y += (f & 0x20) != 0 ? d : -d;
			} else if ((f & 0x20) == 0) {
				y += input.readInt16();
			}
			ys.push(y);
		}

		// ---- Split into contours ----
		var ptIdx = 0;
		for (c in 0...numberOfContours) {
			var last = endPts[c];
			var contour = new Contour();
			while (ptIdx <= last) {
				contour.points.push({
					x: xs[ptIdx],
					y: ys[ptIdx],
					onCurve: (flags[ptIdx] & 0x01) != 0
				});
				ptIdx++;
			}
			contours.push(contour);
		}
	}

	// ------------------------------------------------------------------
	// Composite glyph
	// ------------------------------------------------------------------

	private function parseComposite(font:FontData, input:BytesInput):Void {
		var more = true;
		var haveInstructions = false;

		while (more) {
			var flags = input.readUInt16();
			var componentIndex = input.readUInt16();

			var argsAreXY = (flags & 0x0002) != 0; // ARGS_ARE_XY_VALUES
			var argsAreWords = (flags & 0x0001) != 0; // ARG_1_AND_2_ARE_WORDS

			var arg1:Int;
			var arg2:Int;
			if (argsAreWords) {
				arg1 = argsAreXY ? input.readInt16() : input.readUInt16();
				arg2 = argsAreXY ? input.readInt16() : input.readUInt16();
			} else {
				arg1 = argsAreXY ? input.readInt8() : input.readByte();
				arg2 = argsAreXY ? input.readInt8() : input.readByte();
			}

			var xx = 1.0, xy = 0.0, yx = 0.0, yy = 1.0;

			if ((flags & 0x0008) != 0) {
				// WE_HAVE_A_SCALE
				xx = yy = input.readInt16() / 16384.0;
			} else if ((flags & 0x0040) != 0) {
				// X_AND_Y_SCALE
				xx = input.readInt16() / 16384.0;
				yy = input.readInt16() / 16384.0;
			} else if ((flags & 0x0080) != 0) {
				// TWO_BY_TWO
				xx = input.readInt16() / 16384.0;
				yx = input.readInt16() / 16384.0;
				xy = input.readInt16() / 16384.0;
				yy = input.readInt16() / 16384.0;
			}

			var component = font.getGlyph(componentIndex);
			if (component != null) {
				var dx = 0.0;
				var dy = 0.0;
				if (argsAreXY) {
					// Apply the transform to the offset.
					dx = arg1 * xx + arg2 * xy;
					dy = arg1 * yx + arg2 * yy;
				}
				// Point-matching composites: args consumed, offset not applied.

				for (c in component.contours) {
					var newContour = new Contour();
					for (pt in c.points) {
						newContour.points.push({
							x: pt.x * xx + pt.y * xy + dx,
							y: pt.x * yx + pt.y * yy + dy,
							onCurve: pt.onCurve
						});
					}
					contours.push(newContour);
				}
			}

			if ((flags & 0x0100) != 0)
				haveInstructions = true;
			more = (flags & 0x0020) != 0; // MORE_COMPONENTS
		}

		if (haveInstructions) {
			var instrLen = input.readUInt16();
			input.position += instrLen;
		}
	}

	// ------------------------------------------------------------------
	// XFLShape conversion
	// ------------------------------------------------------------------

	public function toXFLShape(shape:XFLShape, fillStyle:Int = -1, scale:Float = 1.0, x:Float = 0, y:Float = 0):Void {
		for (contour in contours) {
			var edge = contourToEdge(contour, scale, x, y, fillStyle);
			if (edge != null)
				shape.edges.push(edge);
		}
	}

	private static function contourToEdge(contour:Contour, scale:Float, ox:Float, oy:Float, fillStyle:Int):XFLEdge {
		var pts = contour.points;
		var n = pts.length;
		if (n == 0)
			return null;

		// Choose a starting on-curve point.
		var startIdx:Int;
		if (pts[0].onCurve)
			startIdx = 0;
		else if (pts[n - 1].onCurve)
			startIdx = n - 1;
		else
			startIdx = -1;

		var startX:Float;
		var startY:Float;
		if (startIdx >= 0) {
			startX = pts[startIdx].x * scale + ox;
			startY = -pts[startIdx].y * scale + oy;
		} else {
			var a = pts[n - 1];
			var b = pts[0];
			startX = (a.x + b.x) * 0.5 * scale + ox;
			startY = -(a.y + b.y) * 0.5 * scale + oy;
		}

		var edge = new XFLEdge();
		edge.fillStyle0 = -1;
		edge.fillStyle1 = fillStyle;
		edge.strokeStyle = -1;

		var curX = startX;
		var curY = startY;

		var i = (startIdx >= 0) ? (startIdx + 1) % n : 0;
		var consumed = 0;
		var pendingCtrl:Point = null;

		while (consumed < n) {
			var pt = pts[i];
			i = (i + 1) % n;
			consumed++;

			if (pt.onCurve) {
				var px = pt.x * scale + ox;
				var py = -pt.y * scale + oy;

				if (pendingCtrl != null) {
					var cx = pendingCtrl.x * scale + ox;
					var cy = -pendingCtrl.y * scale + oy;
					edge.segments.push(CURVE(curX, curY, cx, cy, px, py));
					pendingCtrl = null;
				} else if (px != curX || py != curY) {
					edge.segments.push(LINE(curX, curY, px, py));
				}

				curX = px;
				curY = py;
			} else {
				if (pendingCtrl != null) {
					// Two off-curve in a row: implied on-curve midpoint.
					var mx = (pendingCtrl.x + pt.x) * 0.5 * scale + ox;
					var my = -(pendingCtrl.y + pt.y) * 0.5 * scale + oy;
					var cx = pendingCtrl.x * scale + ox;
					var cy = -pendingCtrl.y * scale + oy;
					edge.segments.push(CURVE(curX, curY, cx, cy, mx, my));
					curX = mx;
					curY = my;
				}
				pendingCtrl = pt;
			}
		}

		// Close the contour back to the start.
		if (pendingCtrl != null) {
			var cx = pendingCtrl.x * scale + ox;
			var cy = -pendingCtrl.y * scale + oy;
			edge.segments.push(CURVE(curX, curY, cx, cy, startX, startY));
		} else if (curX != startX || curY != startY) {
			edge.segments.push(LINE(curX, curY, startX, startY));
		}

		return edge;
	}
}

private class Contour {
	public var points:Array<Point> = [];

	public function new() {}
}

private typedef Point = {
	x:Float,
	y:Float,
	onCurve:Bool
};

private class GlyphCFFSink implements CFFSink {
	var glyph:Glyph;
	var current:Contour = null;

	public function new(glyph:Glyph) {
		this.glyph = glyph;
	}

	public function moveTo(x:Float, y:Float):Void {
		if (current != null)
			glyph.contours.push(current);
		current = new Contour();
		current.points.push({x: x, y: y, onCurve: true});
	}

	public function lineTo(x:Float, y:Float):Void {
		if (current == null)
			current = new Contour();
		current.points.push({x: x, y: y, onCurve: true});
	}

	public function curveTo(cx1:Float, cy1:Float, cx2:Float, cy2:Float, x:Float, y:Float):Void {
		if (current == null)
			current = new Contour();
		var prev = current.points[current.points.length - 1];
		var px = prev.x, py = prev.y;
		// Approximate the cubic with two quadratics.
		var mx = (px + 3 * cx1 + 3 * cx2 + x) / 8;
		var my = (py + 3 * cy1 + 3 * cy2 + y) / 8;
		var q1x = (px + 2 * cx1) / 3;
		var q1y = (py + 2 * cy1) / 3;
		var q2x = (2 * cx2 + x) / 3;
		var q2y = (2 * cy2 + y) / 3;
		current.points.push({x: q1x, y: q1y, onCurve: false});
		current.points.push({x: mx, y: my, onCurve: true});
		current.points.push({x: q2x, y: q2y, onCurve: false});
		current.points.push({x: x, y: y, onCurve: true});
	}

	public function close():Void {
		if (current != null) {
			glyph.contours.push(current);
			current = null;
		}
	}
}
