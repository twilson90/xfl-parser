package xfl.core;

class Point {
	public var x:Float = 0.0;
	public var y:Float = 0.0;

	public function new(x:Float = 0, y:Float = 0) {
		this.setTo(x, y);
	}

	public function setTo(x:Float, y:Float) {
		this.x = x;
		this.y = y;
		return this;
	}

	public function toJSON() {
		return [x, y];
	}

	public function toString():String {
		return "Point(" + x + " " + y + ")";
	}
}
