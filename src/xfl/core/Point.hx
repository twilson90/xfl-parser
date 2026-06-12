package xfl.core;

class Point {
	public var x:Float = 0.0;
	public var y:Float = 0.0;

	static public var pool:Pool<Point> = new Pool<Point>(() -> new Point(), (p) -> p.setTo(0, 0));

	public function new(x:Float = 0, y:Float = 0) {
		this.setTo(x, y);
	}

	public function setTo(x:Float, y:Float) {
		this.x = x;
		this.y = y;
		return this;
	}

	public function equals(other:Point):Bool {
		return x == other.x && y == other.y;
	}

	public function scale(scale:Float) {
		x *= scale;
		y *= scale;
		return this;
	}

	public function toJSON() {
		return [x, y];
	}

	public function toString():String {
		return "Point(" + x + " " + y + ")";
	}

	public static function distance(a:Point, b:Point):Float {
		return Math.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y));
	}
}
