package xfl.core;

import xfl.core.Types;

class Fill {
	public var _type:FillType = UNKNOWN;

	public function new(type:FillType) {
		_type = type;
	}

	public function toJSON() {
		return {
			_type: _type,
		};
	}
}
