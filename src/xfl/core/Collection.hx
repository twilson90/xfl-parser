package xfl.core;

import xfl.core.Types;
import haxe.ds.StringMap;

class CollectionData<T:NamedEntity> {
	var map:StringMap<T> = new StringMap<T>();
	var keys:Array<String> = [];

	public function new() {}

	public function at(i:Int):T {
		return map.get(keys[i]);
	}

	public function add(value:T):Void {
		map.set(value.name, value);
		keys.push(value.name);
	}

	public function get(key:String):Null<T> {
		return map.get(key);
	}

	public function exists(key:String):Bool {
		return map.exists(key);
	}

	public function remove(key:String):Bool {
		if (!map.exists(key))
			return false;
		map.remove(key);
		keys.remove(key);
		return true;
	}

	public function iterator():Iterator<T> {
		var i = 0;
		var self = this;
		return {
			hasNext: () -> i < keys.length,
			next: () -> self.map.get(keys[i++])
		};
	}

	public function clear():Void {
		map.clear();
		keys = [];
	}

	public function length():Int {
		return keys.length;
	}

	public function toArray() {
		return [for (k in keys) map.get(k)];
	}

	public function toJSON() {
		return toArray();
	}
}

@:forward
abstract Collection<T:NamedEntity>(CollectionData<T>) {
	public inline function new() {
		this = new CollectionData<T>();
	}

	@:arrayAccess public inline function arrayGet(i:Int):T {
		return this.at(i);
	}
}

typedef NamedEntity = {
	name:String
};
