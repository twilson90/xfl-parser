package xfl.core;

import xfl.core.Types;

class Tween {
	public var tweenType:TweenType = NONE;
	public var rotation:TweenRotation = AUTO;
	public var numRotations:Int = 0;
	public var easing:Array<Ease> = [];

	private var _easingMap:Map<EaseTarget, Ease>;

	public function new() {}

	public function evaluateEase(target:EaseTarget, t:Float):Float {
		var ease = getEase(target);
		return ease != null ? ease.evaluate(t) : t;
	}

	public function getEase(target:EaseTarget):Ease {
		if (_easingMap == null) {
			_easingMap = new Map();
			for (ease in easing) {
				_easingMap.set(ease.target, ease);
			}
		}
		return _easingMap.get(target);
	}

	public function toJSON() {
		return {
			tweenType: tweenType,
			rotation: rotation,
			numRotations: numRotations,
			easing: easing,
		};
	}
}
