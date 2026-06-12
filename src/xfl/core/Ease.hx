package xfl.core;

import xfl.core.Types;

class Ease {
	public var target:EaseTarget = ALL;
	public var type:EaseType = CLASSIC;
	public var classicEase:Int = 0;
	public var points:Array<Point> = [];

	public function evaluate(x:Float):Float {
		switch (type) {
			case CLASSIC:
				if (x == 0 || x == 1)
					return x;
				if (classicEase == 0)
					return x;
				var s = classicEase / 100.0;
				if (s < 0) {
					return x * (x * -s + (1 + s));
				} else {
					return x * ((2 - x) * s + (1 - s));
				}
			case CUSTOM:
				return Utils.evaluateBezier(x, cast points);
			case QUAD_IN:
				return x * x;
			case QUAD_OUT:
				return 1 - (1 - x) * (1 - x);
			case QUAD_IN_OUT:
				return (x < 0.5) ? 2 * x * x : 1 - Math.pow(-2 * x + 2, 2) / 2;
			case CUBIC_IN:
				return x * x * x;
			case CUBIC_OUT:
				return 1 - Math.pow(1 - x, 3);
			case CUBIC_IN_OUT:
				return (x < 0.5) ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2;
			case QUART_IN:
				return x * x * x * x;
			case QUART_OUT:
				return 1 - Math.pow(1 - x, 4);
			case QUART_IN_OUT:
				return (x < 0.5) ? 8 * Math.pow(x, 4) : 1 - Math.pow(-2 * x + 2, 4) / 2;
			case QUINT_IN:
				return Math.pow(x, 5);
			case QUINT_OUT:
				return 1 - Math.pow(1 - x, 5);
			case QUINT_IN_OUT:
				return (x < 0.5) ? 16 * Math.pow(x, 5) : 1 - Math.pow(-2 * x + 2, 5) / 2;
			case SINE_IN:
				return 1 - Math.cos((x * Math.PI) / 2);
			case SINE_OUT:
				return Math.sin((x * Math.PI) / 2);
			case SINE_IN_OUT:
				return -(Math.cos(Math.PI * x) - 1) / 2;
			case BACK_IN:
				return 2.70158 * x * x * x - 1.70158 * x * x;
			case BACK_OUT:
				return 1 + 2.70158 * Math.pow(x - 1, 3) + 1.70158 * Math.pow(x - 1, 2);
			case BACK_IN_OUT:
				return x < 0.5 ? (Math.pow(2 * x,
					2) * (2.5949095 * 2 * x - 1.5949095)) / 2 : (Math.pow(2 * x - 2, 2) * (2.5949095 * (2 * x - 2) + 1.5949095) + 2) / 2;
			case CIRC_IN:
				return 1 - Math.sqrt(1 - x * x);
			case CIRC_OUT:
				return Math.sqrt(1 - Math.pow(x - 1, 2));
			case CIRC_IN_OUT:
				return (x < 0.5) ? (1 - Math.sqrt(1 - Math.pow(2 * x, 2))) / 2 : (Math.sqrt(1 - Math.pow(-2 * x + 2, 2)) + 1) / 2;
			case BOUNCE_IN:
				return 1.0 - bounce(1.0 - x);
			case BOUNCE_OUT:
				return bounce(x);
			case BOUNCE_IN_OUT:
				return (x < 0.5) ? 0.5 * (1.0 - bounce(1.0 - 2.0 * x)) : 0.5 * (1.0 + bounce(2.0 * x - 1.0));
			case ELASTIC_IN:
				return elastic(x, 0);
			case ELASTIC_OUT:
				return elastic(x, 1);
			case ELASTIC_IN_OUT:
				return (x < 0.5) ? 0.5 * elastic(x * 2.0, 1) : 0.5 * elastic(2.0 - x * 2.0, 1) + 1.0;
		}
		return Math.NaN;
	}

	public function new() {}

	public function toJSON() {
		return {
			target: target,
			points: points,
		};
	}

	static inline function bounce(x:Float):Float {
		if (x == 0 || x == 1)
			return x;
		var n1 = 7.5625;
		var d1 = 2.75;
		if (x < 1 / d1) {
			return n1 * x * x;
		} else if (x < 2 / d1) {
			x -= 1.5 / d1;
			return n1 * x * x + 0.75;
		} else if (x < 2.5 / d1) {
			x -= 2.25 / d1;
			return n1 * x * x + 0.9375;
		} else {
			x -= 2.625 / d1;
			return n1 * x * x + 0.984375;
		}
	}

	static inline function elastic(x:Float, direction:Int):Float {
		if (x == 0 || x == 1)
			return x;
		var c4 = (2 * Math.PI) / 3;

		if (direction == 1) {
			// OUT
			return Math.pow(2, -10 * x) * Math.sin((x * 10 - 0.75) * c4) + 1;
		} else {
			// IN
			var u = 1.0 - x;
			return 1.0 - (Math.pow(2, -10 * u) * Math.sin((u * 10 - 0.75) * c4) + 1);
		}
	}
}
