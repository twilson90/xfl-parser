package xfl.factory;

import haxe.Json;
import haxe.ds.ObjectMap;
import haxe.ds.StringMap;
import xfl.XFLDocument;

class JSONSerializer {
	var visited:ObjectMap<Dynamic, Bool> = new ObjectMap<Dynamic, Bool>();
	var root:Dynamic;

	public function new(o:XFLDocument) {
		root = toJSON(o);
	}

	public function toString():String {
		return Json.stringify(root, null, "  ");
	}

	private function toJSON(o:Dynamic):Dynamic {
		switch (Type.typeof(o)) {
			case TClass(c):
				if (c == Array) {
					var copy:Array<Dynamic> = [];
					var arr:Array<Dynamic> = cast o;
					for (value in arr) {
						if (value == null)
							continue;
						copy.push(toJSON(value));
					}
					return copy;
				}
				if (c == StringMap) {
					var copy = new StringMap<Dynamic>();
					var map:StringMap<Dynamic> = cast o;
					for (f in map.keys()) {
						var value = map.get(f);
						if (value == null)
							continue;
						copy.set(f, toJSON(value));
					}
					return copy;
				}
				if (c == String) {
					return o;
				}
			case TObject:
			default:
		}
		if (visited.exists(o)) {
			throw "Circular reference detected";
		}
		visited.set(o, true);
		var copy:Dynamic = {};
		if (Reflect.hasField(o, "toJSON")) {
			o = o.toJSON();
		}
		for (f in Reflect.fields(o)) {
			var value = Reflect.field(o, f);
			if (value != null)
				Reflect.setField(copy, f, toJSON(value));
		}
		return copy;
	}
}
