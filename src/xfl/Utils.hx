package xfl;

import haxe.io.Path;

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
}
