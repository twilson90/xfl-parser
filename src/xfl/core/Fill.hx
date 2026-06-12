package xfl.core;

import xfl.core.Types;

class Fill {
	public var _type:FillType = UNKNOWN;

	public function new(type:FillType) {
		_type = type;
	}

	public function copy():Fill {
		throw "copy not implemented";
	}

	public function fade(alpha:Float) {
		throw "fade not implemented";
	}

	public function toJSON() {
		return {
			_type: _type,
		};
	}
}
