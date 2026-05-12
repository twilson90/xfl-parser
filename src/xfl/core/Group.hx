package xfl.core;

import xfl.core.Types;

class Group extends Element {
	public var elements:Array<Element> = [];

	public function new(parent:Entity) {
		super(GROUP, parent);
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			elements: elements,
		});
	}
}
