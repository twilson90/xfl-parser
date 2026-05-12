package xfl;

import haxe.io.Path;
import haxe.ds.StringMap;
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import xfl.core.Types;

class Utils {
	public static function hexStringToInt(color:String):Int {
		if (color.substr(0, 1) == "#")
			color = color.substr(1);
		return Std.parseInt("0x" + color);
	}

	static public function parseXflFixed(hex:String):Float {
		if (hex.charAt(0) == '#')
			hex = hex.substr(1);
		var parts = hex.split(".");
		var intPart = Std.parseInt("0x" + parts[0]);
		if (intPart >= 0x800000)
			intPart -= 0x1000000;
		var fracPart = (parts.length > 1) ? Std.parseInt("0x" + parts[1]) : 0;
		return intPart + fracPart / 256.0;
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
}

typedef Point = {x:Float, y:Float};
