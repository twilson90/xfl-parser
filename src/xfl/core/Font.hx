package xfl.core;

import xfl.core.Types;

class Font extends Entity {
	public var name:String;

	public override function toJSON() {
		return Utils.merge(super.toJSON(), {
			name: name,
		});
	}
}
