package xfl.factory;

import haxe.Json;
import haxe.ds.ObjectMap;
import haxe.ds.StringMap;

class JSONSerializer {
	var visited:ObjectMap<Dynamic, Bool>;

	public function new() {}

	public function serialize(o:Dynamic):String {
		visited = new ObjectMap<Dynamic, Bool>();
		var json = toJSON(o);
		return Json.stringify(json, null, "  ");
	}

	private function toJSONObject(o:Dynamic):Dynamic {
		if (visited.exists(o)) {
			throw "Circular reference detected";
		}
		visited.set(o, true);
		var copy:Dynamic = {};
		var toJSONMethod = Reflect.field(o, "toJSON");
		if (toJSONMethod != null) {
			o = Reflect.callMethod(o, toJSONMethod, []);
			return toJSON(o);
		}
		for (f in Reflect.fields(o)) {
			var value = Reflect.field(o, f);
			if (value != null) {
				Reflect.setField(copy, f, toJSON(value));
			}
		}
		return copy;
	}

	private function toJSON(o:Dynamic):Dynamic {
		var t = Type.typeof(o);
		switch (t) {
			case TClass(c):
				switch (c) {
					case Array:
						var copy:Array<Dynamic> = [];
						var arr:Array<Dynamic> = cast o;
						for (value in arr) {
							copy.push(toJSON(value));
						}
						return copy;
					case StringMap:
						var copy = new StringMap<Dynamic>();
						var map:StringMap<Dynamic> = cast o;
						for (f in map.keys()) {
							var value = map.get(f);
							copy.set(f, toJSON(value));
						}
						return copy;
					case String:
						return o;
					default:
						return toJSONObject(o);
				}
			case TEnum(c):
				return Type.enumIndex(o);
			case TObject:
				return toJSONObject(o);
			default:
				return o;
		}
	}
}
