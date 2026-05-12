package xfl.core;

class Matrix {
	public var a:Float = 1.0;
	public var b:Float = 0.0;
	public var c:Float = 0.0;
	public var d:Float = 1.0;
	public var tx:Float = 0.0;
	public var ty:Float = 0.0;
	public var isIdentity(get, never):Bool;

	static public var empty:Matrix = new Matrix();

	public function new(a:Float = 1, b:Float = 0, c:Float = 0, d:Float = 1, tx:Float = 0, ty:Float = 0) {
		setTo(a, b, c, d, tx, ty);
	}

	public function clone():Matrix {
		return new Matrix(a, b, c, d, tx, ty);
	}

	public function identity():Matrix {
		return setTo(1, 0, 0, 1, 0, 0);
	}

	public inline function setTo(a:Float, b:Float, c:Float, d:Float, tx:Float, ty:Float):Matrix {
		this.a = a;
		this.b = b;
		this.c = c;
		this.d = d;
		this.tx = tx;
		this.ty = ty;
		return this;
	}

	public inline function fromComponents(x:Float, y:Float, rotation:Float, scaleX:Float, scaleY:Float, skew:Float):Matrix {
		var cos = Math.cos(rotation);
		var sin = Math.sin(rotation);
		var tanSkew = Math.tan(skew);
		var a = cos * scaleX;
		var b = sin * scaleX;
		var c = -sin * scaleY + tanSkew * cos * scaleY;
		var d = cos * scaleY + tanSkew * sin * scaleY;
		setTo(a, b, c, d, x, y);
		return this;
	}

	public function copyFrom(matrix:Matrix):Matrix {
		setTo(matrix.a, matrix.b, matrix.c, matrix.d, matrix.tx, matrix.ty);
		return this;
	}

	public function applyOrigin(ox:Float, oy:Float) {
		if (ox != 0 || oy != 0) {
			tx += ox - (ox * a + oy * c);
			ty += oy - (ox * b + oy * d);
		}
		return this;
	}

	public function invert():Matrix {
		var norm = a * d - b * c;
		if (norm == 0) {
			a = b = c = d = 0;
			tx = -tx;
			ty = -ty;
		} else {
			norm = 1.0 / norm;
			var a1 = d * norm;
			d = a * norm;
			a = a1;
			b *= -norm;
			c *= -norm;
			var tx1 = -a * tx - c * ty;
			ty = -b * tx - d * ty;
			tx = tx1;
		}
		return this;
	}

	public function get_isIdentity():Bool {
		return a == 1 && b == 0 && c == 0 && d == 1 && tx == 0 && ty == 0;
	}

	public function toJSON() {
		return [a, b, c, d, tx, ty];
	}

	public function toString():String {
		return "Matrix(" + a + " " + b + " " + c + " " + d + " " + tx + " " + ty + ")";
	}
}
