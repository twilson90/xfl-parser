package xfl;

import haxe.crypto.Md5;
import haxe.io.Path;
import haxe.ds.StringMap;
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import xfl.core.Types;
import xfl.core.Rectangle;
import xfl.core.Point;

using StringTools;

class Utils {
	public static function hexStringToInt(color:String):Int {
		if (color.substr(0, 1) == "#")
			color = color.substr(1);
		return Std.parseInt("0x" + color);
	}

	public static inline function assert(condition:Bool, ?message:String):Void {
		if (!condition) {
			throw "Assertion failed" + (message != null ? ": " + message : "");
		}
	}

	static public function parseXflTwips1(str:String):Float {
		if (str.charCodeAt(0) == "#".code) {
			str = str.substr(1);
			var parts = str.split(".");
			var intPart = Std.parseInt("0x" + parts[0]);
			if (intPart >= 0x800000)
				intPart -= 0x1000000;
			var fracPart = (parts.length > 1) ? Std.parseInt("0x" + parts[1]) : 0;
			return (intPart + fracPart / 256.0) / 20.0;
		} else {
			return Std.parseFloat(str) / 20.0;
		}
	}

	public static function parseXflTwips2(str:String):Float {
		if (str.charCodeAt(0) == "#".code) {
			var hex = str.substr(1);
			var parts = hex.split(".");
			var intPart = Std.parseInt("0x" + parts[0]);
			if (intPart >= 0x800000)
				intPart -= 0x1000000;
			var fracPart = (parts.length > 1) ? Std.parseInt("0x" + parts[1]) : 0;
			var fracScale = Math.pow(16, parts.length > 1 ? parts[1].length : 0);
			return ((intPart + fracPart / fracScale) * 256.0) / 20.0;
		} else {
			return Std.parseFloat(str) * 256.0 / 20.0;
		}
	}

	public static function relativePath(fromPath:String, toPath:String):String {
		var fromParts = Path.normalize(fromPath).split("/").filter(p -> p != "");
		var toParts = Path.normalize(toPath).split("/").filter(p -> p != "");

		// Remove common prefix
		var i = 0;
		while (i < fromParts.length && i < toParts.length && fromParts[i] == toParts[i]) {
			i++;
		}

		// Add ".." for each remaining fromPart
		var relParts = [];
		for (j in i...fromParts.length) {
			relParts.push("..");
		}

		// Add remaining toParts
		for (j in i...toParts.length) {
			relParts.push(toParts[j]);
		}

		if (relParts.length == 0)
			return ".";

		return relParts.join("/");
	}

	public static function merge<T1, T2>(a:T1, b:T2):Dynamic {
		var result:Dynamic = {};
		if (a != null) {
			for (f in Reflect.fields(a)) {
				Reflect.setField(result, f, Reflect.field(a, f));
			}
		}
		if (b != null) {
			for (f in Reflect.fields(b)) {
				Reflect.setField(result, f, Reflect.field(b, f));
			}
		}
		return result;
	}

	public static function objectToStringMap(obj:Dynamic):StringMap<Dynamic> {
		var map = new StringMap<Dynamic>();
		for (field in Reflect.fields(obj)) {
			map.set(field, Reflect.field(obj, field));
		}
		return map;
	}

	public static function evaluateBezier(x:Float, points:Array<Point>):Float {
		if (points == null || points.length < 4)
			return x;

		// iterate segments (every 3 points after first)
		var len = points.length;
		for (i in 0...Std.int((len - 1) / 3)) {
			var idx = i * 3;
			var p0 = points[idx];
			var p1 = points[idx + 1];
			var p2 = points[idx + 2];
			var p3 = points[idx + 3];

			if (x >= p0.x && x <= p3.x) {
				return evalCubicBezier(x, p0, p1, p2, p3);
			}
		}

		// fallback outside range
		if (x < points[0].x)
			return points[0].y;
		return points[len - 1].y;
	}

	static inline function bezier(a:Float, b:Float, c:Float, d:Float, t:Float):Float {
		var mt = 1 - t;
		return mt * mt * mt * a + 3 * mt * mt * t * b + 3 * mt * t * t * c + t * t * t * d;
	}

	static inline function bezierDerivative(a:Float, b:Float, c:Float, d:Float, t:Float):Float {
		var mt = 1 - t;
		return 3 * mt * mt * (b - a) + 6 * mt * t * (c - b) + 3 * t * t * (d - c);
	}

	static inline function evalCubicBezier(x:Float, p0:Point, p1:Point, p2:Point, p3:Point):Float {
		var t = solveT(x, p0.x, p1.x, p2.x, p3.x);
		return bezier(p0.y, p1.y, p2.y, p3.y, t);
	}

	static function solveT(x:Float, x0:Float, x1:Float, x2:Float, x3:Float, iterations:Int = 5):Float {
		var t = x; // good initial guess for normalized curves

		for (i in 0...iterations) {
			var currentX = bezier(x0, x1, x2, x3, t);
			var dx = bezierDerivative(x0, x1, x2, x3, t);

			if (Math.abs(dx) < 1e-6)
				break;

			t -= (currentX - x) / dx;

			// clamp
			if (t < 0)
				t = 0;
			else if (t > 1)
				t = 1;
		}

		return t;
	}

	public static function enumMapToArray<T>(map:Map<T, Dynamic>):Array<Dynamic> {
		var result = [];
		for (key in map.keys()) {
			result[cast key] = map.get(key);
		}
		return result;
	}

	public static function encodeEnumArray(arr:Array<EnumValue>):Array<Dynamic> {
		var out:Array<Dynamic> = [];
		for (e in arr) {
			var args = Type.enumParameters(e);
			out.push(Type.enumIndex(e));
			for (a in args) {
				out.push(a);
			}
		}
		return out;
	}

	public static function decodeEnumArray<T>(arr:Array<Dynamic>, type:Enum<T>, numParams:Array<Int>):Array<T> {
		var out:Array<T> = [];
		var i = 0;
		while (i < arr.length) {
			var index:Int = arr[i++];
			var argCount = numParams[index];
			var args = [];
			for (j in 0...argCount) {
				args.push(arr[i++]);
			}
			out.push(Type.createEnumIndex(cast type, index, args));
		}
		return out;
	}

	public static macro function getArities(t:Expr):ExprOf<Array<Int>> {
		var typePath = switch (t.expr) {
			case EConst(CIdent(name)):
				name;

			case EField(_, _):
				haxe.macro.ExprTools.toString(t);

			case _:
				haxe.macro.ExprTools.toString(t);
		}

		var resolved = Context.getType(typePath);

		var e = switch (resolved) {
			case TEnum(e, _): e.get();
			default: Context.error("Expected enum type: " + typePath, t.pos);
		};

		var arities = [
			for (c in e.constructs)
				switch (c.type) {
					case TFun(args, _):
						args.length;
					case _:
						0;
				}
		];

		return macro $v{arities};
	}

	public static function positiveMod(v:Float, m:Float):Float {
		return ((v % m) + m) % m;
	}

	public static function clamp(v:Float, min:Float = 0, max:Float = 1):Float {
		return Math.max(Math.min(v, max), min);
	}

	public static function lerp(a:Float, b:Float, t:Float):Float {
		return a + (b - a) * t;
	}

	public static function lerpColor(colorA:String, colorB:String, t:Float):String {
		var rgbA = Utils.hexStringToInt(colorA);
		var rA = (rgbA >> 16) & 0xFF;
		var gA = (rgbA >> 8) & 0xFF;
		var bA = rgbA & 0xFF;
		var rgbB = Utils.hexStringToInt(colorB);
		var rB = (rgbB >> 16) & 0xFF;
		var gB = (rgbB >> 8) & 0xFF;
		var bB = rgbB & 0xFF;
		var r = Std.int(Utils.lerp(rA, rB, t));
		var g = Std.int(Utils.lerp(gA, gB, t));
		var b = Std.int(Utils.lerp(bA, bB, t));
		return "#" + StringTools.hex((r << 16) | (g << 8) | b, 6);
	}

	public static function lerpRotation(start:Float, end:Float, t:Float, dir:TweenRotation, numRotations:Int):Float {
		if (dir == NONE)
			return start;

		var TWO_PI = Math.PI * 2;
		var delta = end - start;
		var rotation = 0.0;

		switch (dir) {
			case AUTO:
				var shortest = positiveMod(delta + Math.PI, TWO_PI) - Math.PI;
				rotation = start + shortest * t;

			case CLOCKWISE:
				delta = positiveMod(delta, TWO_PI);
				rotation = start + (delta + numRotations * TWO_PI) * t;

			case COUNTER_CLOCKWISE:
				delta = positiveMod(delta, TWO_PI);

				if (delta > 0)
					delta -= TWO_PI;

				rotation = start + (delta - numRotations * TWO_PI) * t;

			default:
		}

		return positiveMod(rotation, TWO_PI);
	}

	public static function hash(ob:Dynamic):String {
		return Md5.encode(JSON2.serialize(ob));
	}

	public static function zip<T>(a:Array<T>, b:Array<T>):Array<T> {
		var result:Array<T> = [];
		var maxLength = Std.int(Math.max(a.length, b.length));
		for (i in 0...maxLength) {
			result.push(a[i]);
			result.push(b[i]);
		}
		return result;
	}

	public static function hypot(a:Float, b:Float):Float {
		return Math.sqrt(a * a + b * b);
	}

	static function quadExtreme(p0:Float, p1:Float, p2:Float):Float {
		var denom = p0 - 2 * p1 + p2;
		if (denom == 0)
			return -1; // no internal extremum

		var t = (p0 - p1) / denom;
		if (t > 0 && t < 1)
			return t;
		return -1;
	}

	static function quadAt(p0:Float, p1:Float, p2:Float, t:Float):Float {
		var u = 1 - t;
		return u * u * p0 + 2 * u * t * p1 + t * t * p2;
	}

	public static function curveBounds(x0:Float, y0:Float, x1:Float, y1:Float, x2:Float, y2:Float, result:Rectangle) {
		result.expand(x0, y0);
		result.expand(x2, y2);
		var tx = quadExtreme(x0, x1, x2);
		if (tx >= 0) {
			var x = quadAt(x0, x1, x2, tx);
			var y = quadAt(y0, y1, y2, tx);
			result.expand(x, y);
		}
		var ty = quadExtreme(y0, y1, y2);
		if (ty >= 0) {
			var x = quadAt(x0, x1, x2, ty);
			var y = quadAt(y0, y1, y2, ty);
			result.expand(x, y);
		}
	}

	public static function sign(v:Float):Int {
		return v < 0 ? -1 : 1;
	}

	public static function curveLength(x0:Float, y0:Float, x1:Float, y1:Float, x2:Float, y2:Float, ?iterations:Int = 6):Float {
		return recursiveLen(x0, y0, x1, y1, x2, y2, iterations);
	}

	static function recursiveLen(x0:Float, y0:Float, x1:Float, y1:Float, x2:Float, y2:Float, depth:Int):Float {
		// straight-line approximation
		var dx = x2 - x0;
		var dy = y2 - y0;
		var chord = Utils.hypot(dx, dy);

		// control polygon length
		var cont = Utils.hypot(x1 - x0, y1 - y0) + Utils.hypot(x2 - x1, y2 - y1);

		// flat enough?
		if (depth <= 0 || Math.abs(cont - chord) < 0.01) {
			return 0.5 * (cont + chord);
		}

		// subdivide curve
		var x01 = (x0 + x1) * 0.5;
		var y01 = (y0 + y1) * 0.5;
		var x12 = (x1 + x2) * 0.5;
		var y12 = (y1 + y2) * 0.5;

		var x012 = (x01 + x12) * 0.5;
		var y012 = (y01 + y12) * 0.5;

		return recursiveLen(x0, y0, x01, y01, x012, y012, depth - 1) + recursiveLen(x012, y012, x12, y12, x2, y2, depth - 1);
	}
}

typedef Point = {x:Float, y:Float};
