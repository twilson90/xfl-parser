package xfl.core;

class Rectangle {
	public var x:Float = 0.0;
	public var y:Float = 0.0;
	public var width:Float = 0.0;
	public var height:Float = 0.0;

	public function new(x:Float = 0, y:Float = 0, width:Float = 0, height:Float = 0) {
		setTo(x, y, width, height);
	}

	public inline function setTo(x:Float, y:Float, width:Float, height:Float) {
		this.x = x;
		this.y = y;
		this.width = width;
		this.height = height;
	}

	public function toJSON() {
		return [x, y, width, height];
	}

	public function toString():String {
		return "Rectangle(" + x + " " + y + " " + width + " " + height + ")";
	}
}
