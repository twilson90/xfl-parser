package xfl.core;

import xfl.core.Types;

class Instance extends Element {
	public var libraryItemName:String;

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			libraryItemName: libraryItemName,
		});
	}
}
