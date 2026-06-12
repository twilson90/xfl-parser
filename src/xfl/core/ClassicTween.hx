package xfl.core;

import xfl.core.Types;

class ClassicTween extends Tween {
	public var rotation:TweenRotation = AUTO;
	public var numRotations:Int = 0;

	public function new() {
		super();
		tweenType = CLASSIC;
	}

	public override function toJSON() {
		return Utils.merge(super.toJSON(), {
			rotation: rotation,
			numRotations: numRotations,
		});
	}
}
