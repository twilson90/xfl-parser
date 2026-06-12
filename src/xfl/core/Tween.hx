package xfl.core;

import xfl.core.Types;

class Tween {
	public var tweenType:TweenType;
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
				if (ease.target == ALL) {
					_easingMap.set(POSITION, ease);
					_easingMap.set(SCALE, ease);
					_easingMap.set(ROTATION, ease);
					_easingMap.set(COLORS, ease);
					_easingMap.set(FILTERS, ease);
				}
				_easingMap.set(ease.target, ease);
			}
		}
		return _easingMap.get(target);
	}

	public function toJSON() {
		return {
			tweenType: tweenType,
			easing: easing,
		};
	}
}
