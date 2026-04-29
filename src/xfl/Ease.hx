package xfl;

class Ease {
	inline public static function easeLinear(t:Float):Float {
		return t;
	}

	inline public static function easeInQuad(t:Float):Float {
		return t * t;
	}

	inline public static function easeOutQuad(t:Float):Float {
		return t * (2 - t);
	}

	inline public static function easeInOutQuad(t:Float):Float {
		return (t < 0.5) ? 2 * t * t : 1 - Math.pow(-2 * t + 2, 2) / 2;
	}
}
