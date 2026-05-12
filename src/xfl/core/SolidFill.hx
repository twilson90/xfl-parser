package xfl.core;

import xfl.core.Types;

class SolidFill extends Fill {
	public var color:String = "#000000";
	public var alpha:Float = 1.0;

	public function new() {
		super(SOLID);
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			color: color,
			alpha: alpha,
		});
	}
}
