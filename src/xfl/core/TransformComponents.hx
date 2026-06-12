package xfl.core;

class TransformComponents {
	public var x:Float = 0.0;
	public var y:Float = 0.0;
	public var rotation:Float = 0.0;
	public var scaleX:Float = 1.0;
	public var scaleY:Float = 1.0;
	public var skew:Float = 0.0;

	public static var pool:Pool<TransformComponents> = new Pool<TransformComponents>(() -> new TransformComponents(), (t) -> t.identity());

	public function new(x:Float = 0, y:Float = 0, rotation:Float = 0, scaleX:Float = 1, scaleY:Float = 1, skew:Float = 0) {
		setTo(x, y, rotation, scaleX, scaleY, skew);
	}

	public inline function setTo(x:Float, y:Float, rotation:Float, scaleX:Float, scaleY:Float, skew:Float) {
		this.x = x;
		this.y = y;
		this.rotation = rotation;
		this.scaleX = scaleX;
		this.scaleY = scaleY;
		this.skew = skew;
	}

	public inline function identity() {
		setTo(0, 0, 0, 1, 1, 0);
	}

	public inline function fromMatrix(matrix:Matrix):TransformComponents {
		var a = matrix.a;
		var b = matrix.b;
		var c = matrix.c;
		var d = matrix.d;
		var tx = matrix.tx;
		var ty = matrix.ty;

		var scaleX = Math.sqrt(a * a + b * b);

		if (scaleX != 0) {
			a /= scaleX;
			b /= scaleX;
		}

		var skew = a * c + b * d;

		c -= a * skew;
		d -= b * skew;

		var scaleY = Math.sqrt(c * c + d * d);

		if (scaleY != 0) {
			c /= scaleY;
			d /= scaleY;
			skew /= scaleY;
		}

		// preserve reflection
		var det = matrix.a * matrix.d - matrix.b * matrix.c;
		if (det < 0) {
			scaleX = -scaleX;
			a = -a;
			b = -b;
			skew = -skew;
		}

		var rotation = Math.atan2(b, a);
		skew = Math.atan(skew);

		setTo(tx, ty, rotation, scaleX, scaleY, skew);
		return this;
	}

	public function toString() {
		return "TransformComponents(" + x + " " + y + " " + rotation + " " + scaleX + " " + scaleY + " " + skew + ")";
	}
}
