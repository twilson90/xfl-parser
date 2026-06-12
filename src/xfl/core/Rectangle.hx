package xfl.core;

class Rectangle {
	public var x:Float = 0.0;
	public var y:Float = 0.0;
	public var width:Float = 0.0;
	public var height:Float = 0.0;
	public var area(get, never):Float;
	public var perimeter(get, never):Float;
	public var left(get, set):Float;
	public var top(get, set):Float;
	public var right(get, set):Float;
	public var bottom(get, set):Float;

	public function new(x:Float = 0, y:Float = 0, width:Float = 0, height:Float = 0) {
		setTo(x, y, width, height);
	}

	public inline function setTo(x:Float, y:Float, width:Float, height:Float) {
		this.x = x;
		this.y = y;
		this.width = width;
		this.height = height;
	}

	public function expand(x:Float, y:Float, width:Float = 0, height:Float = 0) {
		if (Math.isNaN(x) || Math.isNaN(y))
			throw "NaN";
		if (Math.isNaN(this.x) || Math.isNaN(this.y) || Math.isNaN(this.width) || Math.isNaN(this.height)) {
			this.x = x;
			this.y = y;
			this.width = 0;
			this.height = 0;
			return;
		}

		var cacheRight = right;
		var cacheBottom = bottom;

		if (this.x > x) {
			this.x = x;
			this.width = cacheRight - x;
		}
		if (this.y > y) {
			this.y = y;
			this.height = cacheBottom - y;
		}
		if (cacheRight < x + width)
			this.width = x + width - this.x;
		if (cacheBottom < y + height)
			this.height = y + height - this.y;
	}

	public function expandRect(rect:Rectangle) {
		expand(rect.x, rect.y, rect.width, rect.height);
	}

	public function toJSON() {
		return [x, y, width, height];
	}

	public function toString():String {
		return "Rectangle(" + x + " " + y + " " + width + " " + height + ")";
	}

	public static function difference(rect1:Rectangle, rect2:Rectangle, result:Rectangle) {
		result.x = rect1.x - rect2.x;
		result.y = rect1.y - rect2.y;
		result.width = rect1.right - rect2.right;
		result.height = rect1.bottom - rect2.bottom;
		return result;
	}

	// ---------------------------------------------------------------------------

	private function get_left():Float {
		return x;
	}

	private function set_left(value:Float) {
		return x = value;
	}

	private function get_top():Float {
		return y;
	}

	private function set_top(value:Float) {
		return y = value;
	}

	private function get_right():Float {
		return x + width;
	}

	private function set_right(value:Float):Float {
		width = value - x;
		return value;
	}

	private function get_bottom():Float {
		return y + height;
	}

	private function set_bottom(value:Float):Float {
		height = value - y;
		return value;
	}

	private function get_area():Float {
		return width * height;
	}

	private function get_perimeter():Float {
		return 2 * (width + height);
	}
}
