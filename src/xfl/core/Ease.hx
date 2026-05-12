package xfl.core;

import xfl.core.Types;

class Ease {
	public var target:EaseTarget = ALL;
	public var points:Array<Point> = [];

	public function evaluate(x:Float):Float {
		return Utils.evaluateBezier(x, cast points);
	}

	public function new() {}

	public function toJSON() {
		return {
			target: target,
			points: points,
		};
	}
}
