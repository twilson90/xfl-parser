package xfl.text;

import haxe.io.Bytes;

typedef CFFIndex = {
	var dataStart:Int;
	var offsets:Array<Int>;
	var end:Int;
}

interface CFFSink {
	public function moveTo(x:Float, y:Float):Void;
	public function lineTo(x:Float, y:Float):Void;
	public function curveTo(cx1:Float, cy1:Float, cx2:Float, cy2:Float, x:Float, y:Float):Void;
	public function close():Void;
}

/**
 * Minimal CFF (Compact Font Format) reader + Type 2 charstring interpreter.
 * Emits path commands to a CFFSink; coordinates are in font units.
 */
class CFF {
	public var bytes:Bytes;

	var charStrings:CFFIndex;
	var globalSubrs:CFFIndex;
	var localSubrs:CFFIndex;

	public function new(bytes:Bytes, cffStart:Int) {
		this.bytes = bytes;
		parse(cffStart);
	}

	public function run(gid:Int, sink:CFFSink):Void {
		var cs = getCharString(gid);
		if (cs == null)
			return;
		new CFFInterpreter(this, sink).run(cs);
	}

	inline function numCharStrings():Int
		return charStrings == null ? 0 : charStrings.offsets.length - 1;

	inline function numGlobalSubrs():Int
		return globalSubrs == null ? 0 : globalSubrs.offsets.length - 1;

	inline function numLocalSubrs():Int
		return localSubrs == null ? 0 : localSubrs.offsets.length - 1;

	function getCharString(gid:Int):Bytes
		return sliceIndex(charStrings, gid);

	function getGlobalSubr(i:Int):Bytes
		return sliceIndex(globalSubrs, i);

	function getLocalSubr(i:Int):Bytes
		return sliceIndex(localSubrs, i);

	inline function sliceIndex(idx:CFFIndex, i:Int):Bytes {
		if (idx == null || i < 0 || i >= idx.offsets.length - 1)
			return null;
		var s = idx.dataStart + idx.offsets[i] - 1;
		var e = idx.dataStart + idx.offsets[i + 1] - 1;
		return e > s ? bytes.sub(s, e - s) : null;
	}

	function parse(start:Int):Void {
		var hdrSize = bytes.get(start + 2);
		var p = start + hdrSize;

		var nameIdx = readIndex(p);
		p = nameIdx.end;
		var topDictIdx = readIndex(p);
		p = topDictIdx.end;
		var stringIdx = readIndex(p);
		p = stringIdx.end;
		globalSubrs = readIndex(p);
		p = globalSubrs.end;

		var topDict = parseDict(sliceIndex(topDictIdx, 0));

		var csOff = getOp(topDict, 17, 0);
		if (csOff == null)
			return;
		charStrings = readIndex(start + Std.int(csOff));

		var priv = topDict.get(18);
		if (priv != null && priv.length >= 2) {
			var privSize = Std.int(priv[0]);
			var privOffset = Std.int(priv[1]);
			var privAbs = start + privOffset;
			var privDict = parseDict(bytes.sub(privAbs, privSize));
			var subrsRel = getOp(privDict, 19, 0);
			if (subrsRel != null)
				localSubrs = readIndex(privAbs + Std.int(subrsRel));
		}
	}

	function readIndex(pos:Int):CFFIndex {
		var count = readU16(pos);
		pos += 2;
		if (count == 0)
			return {dataStart: pos, offsets: [], end: pos};
		var offSize = bytes.get(pos++);
		var offsets = new Array<Int>();
		for (i in 0...count + 1) {
			var v = 0;
			for (k in 0...offSize)
				v = (v << 8) | bytes.get(pos++);
			offsets.push(v);
		}
		var dataStart = pos;
		return {dataStart: dataStart, offsets: offsets, end: dataStart + offsets[count] - 1};
	}

	inline function readU16(pos:Int):Int
		return (bytes.get(pos) << 8) | bytes.get(pos + 1);

	function parseDict(d:Bytes):Map<Int, Array<Float>> {
		var result = new Map<Int, Array<Float>>();
		var operands = new Array<Float>();
		var i = 0;
		while (i < d.length) {
			var b = d.get(i++);
			if (b == 28) {
				var v = (d.get(i) << 8) | d.get(i + 1);
				if (v >= 0x8000)
					v -= 0x10000;
				operands.push(v);
				i += 2;
			} else if (b == 29) {
				operands.push((d.get(i) << 24) | (d.get(i + 1) << 16) | (d.get(i + 2) << 8) | d.get(i + 3));
				i += 4;
			} else if (b == 30) {
				var sb = new StringBuf();
				var done = false;
				while (i < d.length && !done) {
					var v = d.get(i++);
					for (n in 0...2) {
						var nib = (n == 0) ? (v >> 4) : (v & 0xF);
						if (nib == 0xF) {
							done = true;
							break;
						}
						if (nib == 0xA)
							sb.add(".");
						else if (nib == 0xB)
							sb.add("E");
						else if (nib == 0xC)
							sb.add("E-");
						else if (nib == 0xE)
							sb.add("-");
						else
							sb.add(Std.string(nib));
					}
				}
				operands.push(Std.parseFloat(sb.toString()));
			} else if (b >= 32 && b <= 246) {
				operands.push(b - 139);
			} else if (b >= 247 && b <= 250) {
				operands.push((b - 247) * 256 + d.get(i++) + 108);
			} else if (b >= 251 && b <= 254) {
				operands.push(-(b - 251) * 256 - d.get(i++) - 108);
			} else {
				var op = (b == 12) ? 1200 + d.get(i++) : b;
				result.set(op, operands);
				operands = [];
			}
		}
		return result;
	}

	static function getOp(d:Map<Int, Array<Float>>, op:Int, idx:Int):Null<Float> {
		var a = d.get(op);
		if (a == null || idx >= a.length)
			return null;
		return a[idx];
	}
}

/**
 * Executes a single Type 2 charstring.
 */
@:access(xfl.text.CFF)
private class CFFInterpreter {
	var cff:CFF;
	var sink:CFFSink;
	var stack:Array<Float> = [];
	var x:Float = 0;
	var y:Float = 0;
	var nStems:Int = 0;
	var haveWidth:Bool = false;
	var open:Bool = false;
	var gsubrBias:Int;
	var lsubrBias:Int;

	public function new(cff:CFF, sink:CFFSink) {
		this.cff = cff;
		this.sink = sink;
		gsubrBias = computeBias(cff.numGlobalSubrs());
		lsubrBias = computeBias(cff.numLocalSubrs());
	}

	public function run(cs:Bytes):Void {
		exec(cs, 0);
		close();
	}

	static function computeBias(n:Int):Int {
		if (n < 1240)
			return 107;
		if (n < 33900)
			return 1131;
		return 32768;
	}

	function exec(cs:Bytes, depth:Int):Void {
		if (depth > 10)
			return;
		var i = 0;
		while (i < cs.length) {
			var b = cs.get(i++);

			// operands
			if (b == 28) {
				var v = (cs.get(i) << 8) | cs.get(i + 1);
				if (v >= 0x8000)
					v -= 0x10000;
				stack.push(v);
				i += 2;
				continue;
			}
			if (b == 255) {
				var v = (cs.get(i) << 24) | (cs.get(i + 1) << 16) | (cs.get(i + 2) << 8) | cs.get(i + 3);
				stack.push(v / 65536.0);
				i += 4;
				continue;
			}
			if (b >= 32 && b <= 246) {
				stack.push(b - 139);
				continue;
			}
			if (b >= 247 && b <= 250) {
				stack.push((b - 247) * 256 + cs.get(i++) + 108);
				continue;
			}
			if (b >= 251 && b <= 254) {
				stack.push(-(b - 251) * 256 - cs.get(i++) - 108);
				continue;
			}

			switch (b) {
				case 1, 3, 18, 23:
					stem();
				case 19, 20:
					stem();
					i += Std.int((nStems + 7) / 8);
				case 4: // vmoveto
					if (!haveWidth && stack.length == 2) {
						stack.shift();
						haveWidth = true;
					}
					y += stack.pop();
					moveTo(x, y);
				case 22: // hmoveto
					if (!haveWidth && stack.length == 2) {
						stack.shift();
						haveWidth = true;
					}
					x += stack.pop();
					moveTo(x, y);
				case 21: // rmoveto
					if (!haveWidth && stack.length == 3) {
						stack.shift();
						haveWidth = true;
					}
					var dy = stack.pop();
					var dx = stack.pop();
					x += dx;
					y += dy;
					moveTo(x, y);
				case 5: // rlineto
					var j = 0;
					while (j + 1 < stack.length) {
						x += stack[j];
						y += stack[j + 1];
						sink.lineTo(x, y);
						j += 2;
					}
					stack = [];
				case 6: // hlineto
					var horiz = true;
					for (v in stack) {
						if (horiz)
							x += v;
						else
							y += v;
						sink.lineTo(x, y);
						horiz = !horiz;
					}
					stack = [];
				case 7: // vlineto
					var horiz = false;
					for (v in stack) {
						if (horiz)
							x += v;
						else
							y += v;
						sink.lineTo(x, y);
						horiz = !horiz;
					}
					stack = [];
				case 8: // rrcurveto
					var j = 0;
					while (j + 5 < stack.length) {
						var cx1 = x + stack[j], cy1 = y + stack[j + 1];
						var cx2 = cx1 + stack[j + 2], cy2 = cy1 + stack[j + 3];
						x = cx2 + stack[j + 4];
						y = cy2 + stack[j + 5];
						sink.curveTo(cx1, cy1, cx2, cy2, x, y);
						j += 6;
					}
					stack = [];
				case 10: // callsubr
					var idx = Std.int(stack.pop()) + lsubrBias;
					var sub = cff.getLocalSubr(idx);
					if (sub != null)
						exec(sub, depth + 1);
				case 29: // callgsubr
					var idx = Std.int(stack.pop()) + gsubrBias;
					var sub = cff.getGlobalSubr(idx);
					if (sub != null)
						exec(sub, depth + 1);
				case 11: // return
					return;
				case 14: // endchar
					if (!haveWidth && stack.length == 1) {
						stack.shift();
						haveWidth = true;
					}
					close();
					return;
				case 24: // rcurveline
					var j = 0;
					while (j + 5 < stack.length - 2) {
						var cx1 = x + stack[j], cy1 = y + stack[j + 1];
						var cx2 = cx1 + stack[j + 2], cy2 = cy1 + stack[j + 3];
						x = cx2 + stack[j + 4];
						y = cy2 + stack[j + 5];
						sink.curveTo(cx1, cy1, cx2, cy2, x, y);
						j += 6;
					}
					if (j + 1 < stack.length) {
						x += stack[j];
						y += stack[j + 1];
						sink.lineTo(x, y);
					}
					stack = [];
				case 25: // rlinecurve
					var j = 0;
					while (j + 1 < stack.length - 6) {
						x += stack[j];
						y += stack[j + 1];
						sink.lineTo(x, y);
						j += 2;
					}
					if (j + 5 < stack.length) {
						var cx1 = x + stack[j], cy1 = y + stack[j + 1];
						var cx2 = cx1 + stack[j + 2], cy2 = cy1 + stack[j + 3];
						x = cx2 + stack[j + 4];
						y = cy2 + stack[j + 5];
						sink.curveTo(cx1, cy1, cx2, cy2, x, y);
					}
					stack = [];
				case 26: // vvcurveto
					var j = 0;
					var dx1 = 0.0;
					if (stack.length % 4 == 1)
						dx1 = stack[j++];
					while (j + 3 < stack.length) {
						var cx1 = x + dx1, cy1 = y + stack[j];
						var cx2 = cx1 + stack[j + 1], cy2 = cy1 + stack[j + 2];
						x = cx2;
						y = cy2 + stack[j + 3];
						sink.curveTo(cx1, cy1, cx2, cy2, x, y);
						j += 4;
						dx1 = 0;
					}
					stack = [];
				case 27: // hhcurveto
					var j = 0;
					var dy1 = 0.0;
					if (stack.length % 4 == 1)
						dy1 = stack[j++];
					while (j + 3 < stack.length) {
						var cx1 = x + stack[j], cy1 = y + dy1;
						var cx2 = cx1 + stack[j + 1], cy2 = cy1 + stack[j + 2];
						x = cx2 + stack[j + 3];
						y = cy2;
						sink.curveTo(cx1, cy1, cx2, cy2, x, y);
						j += 4;
						dy1 = 0;
					}
					stack = [];
				case 30:
					vhHv(false);
				case 31:
					vhHv(true);
				case 12:
					flexOp(cs.get(i++));
				default:
					return;
			}
		}
	}

	/**
	 * vhcurveto (startH=false) and hvcurveto (startH=true).
	 *
	 * Per spec, when the final curve has 5 arguments, the extra argument
	 * goes to the *other* axis from the 4th:
	 *
	 *   hvcurveto:  dx1 dx2 dy2 dy3 {dxa dxb dyb dyc}*  [dxf]
	 *               → last curve: (dxa dxb dyb dyc) + endpoint (cx2+dxf, cy2+dyc)
	 *   vhcurveto:  dy1 dx2 dy2 dx3 {dxa dxb dyb dyc}*  [dyf]
	 *               → last curve: (dxa dxb dyb dyc) + endpoint (cx2+dxc, cy2+dyf)
	 */
	function vhHv(startH:Bool):Void {
		var horiz = startH;
		var j = 0, n = stack.length;
		while (j + 3 < n) {
			var cx1:Float, cy1:Float, cx2:Float, cy2:Float;
			var last = (j + 7 >= n);
			if (horiz) {
				// hvcurveto segment: dx1 is horizontal
				cx1 = x + stack[j];
				cy1 = y;
				cx2 = cx1 + stack[j + 1];
				cy2 = cy1 + stack[j + 2];
				if (last && (n - j) == 5) {
					// dx1 dx2 dy2 dy3 dxf → endpoint (cx2 + dxf, cy2 + dy3)
					x = cx2 + stack[j + 4];
					y = cy2 + stack[j + 3];
				} else {
					x = cx2;
					y = cy2 + stack[j + 3];
				}
			} else {
				// vhcurveto segment: dy1 is vertical
				cx1 = x;
				cy1 = y + stack[j];
				cx2 = cx1 + stack[j + 1];
				cy2 = cy1 + stack[j + 2];
				if (last && (n - j) == 5) {
					// dy1 dx2 dy2 dx3 dyf → endpoint (cx2 + dx3, cy2 + dyf)
					x = cx2 + stack[j + 3];
					y = cy2 + stack[j + 4];
				} else {
					x = cx2 + stack[j + 3];
					y = cy2;
				}
			}
			sink.curveTo(cx1, cy1, cx2, cy2, x, y);
			horiz = !horiz;
			j += 4;
		}
		stack = [];
	}

	function flexOp(b2:Int):Void {
		switch (b2) {
			case 34: // hflex
				var y0 = y;
				var cx1 = x + stack[0], cy1 = y;
				var cx2 = cx1 + stack[1], cy2 = cy1 + stack[2];
				var ex = cx2 + stack[3], ey = cy2;
				var d1 = ex + stack[4], d1y = ey;
				var d2 = d1 + stack[5], d2y = d1y - stack[2];
				x = d2 + stack[6];
				y = d2y;
				sink.curveTo(cx1, cy1, cx2, cy2, ex, ey);
				sink.curveTo(d1, d1y, d2, d2y, x, y);
				y = y0;
				stack = [];
			case 35: // flex
				var cx1 = x + stack[0], cy1 = y + stack[1];
				var cx2 = cx1 + stack[2], cy2 = cy1 + stack[3];
				var ex = cx2 + stack[4], ey = cy2 + stack[5];
				var d1 = ex + stack[6], d1y = ey + stack[7];
				var d2 = d1 + stack[8], d2y = d1y + stack[9];
				x = d2 + stack[10];
				y = d2y + stack[11];
				sink.curveTo(cx1, cy1, cx2, cy2, ex, ey);
				sink.curveTo(d1, d1y, d2, d2y, x, y);
				stack = [];
			case 36: // hflex1
				var y0 = y;
				var cx1 = x + stack[0], cy1 = y + stack[1];
				var cx2 = cx1 + stack[2], cy2 = cy1 + stack[3];
				var ex = cx2 + stack[4], ey = cy2;
				var d1 = ex + stack[5], d1y = ey;
				var d2 = d1 + stack[6], d2y = d1y + stack[7];
				x = d2 + stack[8];
				y = y0;
				sink.curveTo(cx1, cy1, cx2, cy2, ex, ey);
				sink.curveTo(d1, d1y, d2, d2y, x, y);
				stack = [];
			case 37: // flex1
				var x0 = x, y0 = y;
				var cx1 = x + stack[0], cy1 = y + stack[1];
				var cx2 = cx1 + stack[2], cy2 = cy1 + stack[3];
				var ex = cx2 + stack[4], ey = cy2 + stack[5];
				var d1 = ex + stack[6], d1y = ey + stack[7];
				var d2 = d1 + stack[8], d2y = d1y + stack[9];
				var dxs = stack[0] + stack[2] + stack[4] + stack[6] + stack[8];
				var dys = stack[1] + stack[3] + stack[5] + stack[7] + stack[9];
				if (Math.abs(dxs) > Math.abs(dys)) {
					x = d2 + stack[10];
					y = y0;
				} else {
					x = x0;
					y = d2y + stack[10];
				}
				sink.curveTo(cx1, cy1, cx2, cy2, ex, ey);
				sink.curveTo(d1, d1y, d2, d2y, x, y);
				stack = [];
		}
	}

	function stem():Void {
		if (!haveWidth && (stack.length % 2) == 1) {
			stack.shift();
			haveWidth = true;
			nStems += Std.int((stack.length) / 2);
		} else {
			nStems += Std.int(stack.length / 2);
		}
		stack = [];
	}

	function moveTo(px:Float, py:Float):Void {
		if (open) {
			sink.close();
			open = false;
		}
		sink.moveTo(px, py);
		open = true;
	}

	function close():Void {
		if (open) {
			sink.close();
			open = false;
		}
	}
}
