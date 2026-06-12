package xfl.core;

import xfl.core.Types;

class Matrix {
	public var a:Float = 1.0;
	public var b:Float = 0.0;
	public var c:Float = 0.0;
	public var d:Float = 1.0;
	public var tx:Float = 0.0;
	public var ty:Float = 0.0;
	public var isIdentity(get, never):Bool;

	static public var empty:Matrix = new Matrix();
	static public var pool:Pool<Matrix> = new Pool<Matrix>(() -> new Matrix(), (m) -> m.identity());

	public function new(a:Float = 1, b:Float = 0, c:Float = 0, d:Float = 1, tx:Float = 0, ty:Float = 0) {
		setTo(a, b, c, d, tx, ty);
	}

	public function copy():Matrix {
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

	public function multiply(m:Matrix):Matrix {
		var a1 = a * m.a + b * m.c;
		b = a * m.b + b * m.d;
		a = a1;

		var c1 = c * m.a + d * m.c;
		d = c * m.b + d * m.d;
		c = c1;

		var tx1 = tx * m.a + ty * m.c + m.tx;
		ty = tx * m.b + ty * m.d + m.ty;
		tx = tx1;
		return this;
	}

	public function lerp(m2:Matrix, t:Float):Matrix {
		a = Utils.lerp(a, m2.a, t);
		b = Utils.lerp(b, m2.b, t);
		c = Utils.lerp(c, m2.c, t);
		d = Utils.lerp(d, m2.d, t);
		tx = Utils.lerp(tx, m2.tx, t);
		ty = Utils.lerp(ty, m2.ty, t);
		return this;
	}

	public static function lerpTRS(m1:Matrix, origin1:Point, m2:Matrix, origin2:Point, tPosition:Float, tRotation:Float, tScale:Float, rotation:TweenRotation,
			numRotations:Int, target:Matrix):Matrix {
		var t1 = TransformComponents.pool.get();
		var t2 = TransformComponents.pool.get();
		var temp = Matrix.pool.get();
		temp.copyFrom(m1);
		temp.applyOrigin(-origin1.x, -origin1.y);
		t1.fromMatrix(temp);
		temp.copyFrom(m2);
		temp.applyOrigin(-origin2.x, -origin2.y);
		t2.fromMatrix(temp);

		var x = Utils.lerp(t1.x, t2.x, tPosition);
		var y = Utils.lerp(t1.y, t2.y, tPosition);
		var rotation = Utils.lerpRotation(t1.rotation, t2.rotation, tRotation, rotation, numRotations);
		var scaleX = Utils.lerp(t1.scaleX, t2.scaleX, tScale);
		var scaleY = Utils.lerp(t1.scaleY, t2.scaleY, tScale);
		var skew = Utils.lerp(t1.skew, t2.skew, tScale);

		var m = target.fromComponents(x, y, rotation, scaleX, scaleY, skew);

		// this is not how Flash works, if transformationPoint changes it makes a mess of it.
		// However if we lerp it we get a better result, but not Flash accurate.
		var ox = Utils.lerp(origin1.x, origin2.x, tPosition);
		var oy = Utils.lerp(origin1.y, origin2.y, tPosition);
		m.applyOrigin(ox, oy);
		// more accurate to Flash:
		// m.applyOrigin(origin1.x, origin2.x);

		Matrix.pool.release(temp);
		TransformComponents.pool.release(t1);
		TransformComponents.pool.release(t2);

		return m;
	}
}
