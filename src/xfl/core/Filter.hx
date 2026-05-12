package xfl.core;

import xfl.core.Types;
import haxe.ds.StringMap;
import haxe.crypto.Md5;

class Filter extends Entity {
	public var _type:FilterType = UNKNOWN;
	public var params:StringMap<Dynamic> = new StringMap<Dynamic>();
	public var hash(get, never):String;

	public function new(type:FilterType) {
		_type = type;
		super();
	}

	private function get_hash():String {
		return Md5.encode(_type + " " + params.toString());
	}

	public override function toJSON() {
		return Utils.merge(super.toJSON(), {
			_type: _type,
			params: params,
		});
	}
}
