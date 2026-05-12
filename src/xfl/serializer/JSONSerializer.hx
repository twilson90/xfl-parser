package xfl.serializer;

import haxe.Json;
import haxe.ds.ObjectMap;
import haxe.ds.StringMap;
import xfl.Serializer;

class JSONSerializer extends Serializer {
	var visited:ObjectMap<Dynamic, Bool> = new ObjectMap<Dynamic, Bool>();
	var identities:ObjectMap<Dynamic, Dynamic> = new ObjectMap<Dynamic, Dynamic>();

	public override function serialize():String {
		visited.clear();
		return Json.stringify(fix(document));
	}

	function fix(o:Dynamic):Dynamic {
		if (o == null)
			return null;

		switch (Type.typeof(o)) {
			case TClass(c):
				switch (c) {
					case String:
						return o;

					case Array:
						return fixArray(o);

					case StringMap:
						return fixStringMap(o);

					default:
						return fixObject(o, c);
				}

			case TObject:
				return fixObject(o, null);

			case TEnum(_):
				return Type.enumIndex(o);

			default:
				return o;
		}
	}

	function fixArray(o:Dynamic):Dynamic {
		var result:Array<Dynamic> = [];

		for (element in (cast o : Array<Dynamic>)) {
			var value = fix(element);
			if (value != null)
				result.push(value);
		}

		return result.length > 0 ? result : null;
	}

	function fixStringMap(o:Dynamic):Dynamic {
		var out:Dynamic = new StringMap<Dynamic>();
		var map:StringMap<Dynamic> = cast o;

		for (k in map.keys()) {
			var value = fix(map.get(k));
			if (value != null)
				out.set(k, value);
		}

		return out;
	}

	function fixObject(o:Dynamic, c:Class<Dynamic>):Dynamic {
		if (visited.exists(o))
			throw "Circular reference detected";

		visited.set(o, true);

		var toJSONMethod = Reflect.field(o, "toJSON");
		if (toJSONMethod != null) {
			o = fix(Reflect.callMethod(o, toJSONMethod, []));
		} else {
			var out:Dynamic = {};
			for (f in Reflect.fields(o)) {
				var value = fix(Reflect.field(o, f));
				if (value == null)
					continue;
				Reflect.setField(out, f, value);
			}
			o = out;
		}

		// if (c != null) {
		// 	if (!identities.exists(c)) {
		// 		var identity = fixObject(Type.createInstance(c, []), null);
		// 		identities.set(c, identity);
		// 	}
		// 	var identity = identities.get(c);
		// 	if (Type.typeof(o) == TObject) {
		// 		o = removeDefaults(o, identity);
		// 	} else {
		// 		if (deepEquals(o, identity))
		// 			o = null;
		// 	}
		// }

		return o;
	}

	function removeDefaults(o:Dynamic, identity:Dynamic) {
		var fields = Reflect.fields(identity);
		for (f in fields) {
			if (f.substring(0, 1) == '_')
				continue;
			if (Reflect.hasField(o, f))
				continue;
			var value1 = Reflect.field(o, f);
			var value2 = Reflect.field(identity, f);
			if (deepEquals(value1, value2)) {
				Reflect.deleteField(o, f);
			}
		}
		return o;
	}

	function deepEquals(a:Dynamic, b:Dynamic):Bool {
		if (a == b)
			return true;

		if (a == null || b == null)
			return false;

		var ta = Type.typeof(a);
		var tb = Type.typeof(b);

		if (Type.enumEq(ta, tb) == false)
			return false;

		switch (ta) {
			case TInt, TFloat, TBool, TNull:
				return a == b;

			case TEnum(_):
				return Type.enumEq(a, b);

			case TClass(c):
				switch (c) {
					case String:
						return a == b;

					case Array:
						var aa:Array<Dynamic> = cast a;
						var ab:Array<Dynamic> = cast b;

						if (aa.length != ab.length)
							return false;

						for (i in 0...aa.length) {
							if (!deepEquals(aa[i], ab[i]))
								return false;
						}

						return true;

					default:
						return deepObjectEquals(a, b);
				}

			case TObject:
				return deepObjectEquals(a, b);

			case TFunction:
				return false;

			case TUnknown:
				return false;
		}
	}

	function deepObjectEquals(a:Dynamic, b:Dynamic):Bool {
		var fa = Reflect.fields(a);
		var fb = Reflect.fields(b);

		if (fa.length != fb.length)
			return false;

		for (f in fa) {
			if (!Reflect.hasField(b, f))
				return false;

			if (!deepEquals(Reflect.field(a, f), Reflect.field(b, f)))
				return false;
		}

		return true;
	}
}
