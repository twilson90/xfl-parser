package xfl.core;

import xfl.core.Types;

class ColorTransform {
	public var alphaMultiplier:Float = 1;
	public var redMultiplier:Float = 1;
	public var greenMultiplier:Float = 1;
	public var blueMultiplier:Float = 1;
	public var alphaOffset:Int = 0;
	public var redOffset:Int = 0;
	public var greenOffset:Int = 0;
	public var blueOffset:Int = 0;

	static public var empty:ColorTransform = new ColorTransform();

	static public var pool:Pool<ColorTransform> = new Pool<ColorTransform>(() -> new ColorTransform(), (ct) -> ct.identity());

	public function new(alphaMultiplier:Float = 1, redMultiplier:Float = 1, greenMultiplier:Float = 1, blueMultiplier:Float = 1, alphaOffset:Int = 0,
			redOffset:Int = 0, greenOffset:Int = 0, blueOffset:Int = 0) {
		setTo(alphaMultiplier, redMultiplier, greenMultiplier, blueMultiplier, alphaOffset, redOffset, greenOffset, blueOffset);
	}

	public function identity() {
		setTo(1, 1, 1, 1, 0, 0, 0, 0);
		return this;
	}

	public inline function setTo(alphaMultiplier:Float, redMultiplier:Float, greenMultiplier:Float, blueMultiplier:Float, alphaOffset:Int, redOffset:Int,
			greenOffset:Int, blueOffset:Int) {
		this.alphaMultiplier = alphaMultiplier;
		this.redMultiplier = redMultiplier;
		this.greenMultiplier = greenMultiplier;
		this.blueMultiplier = blueMultiplier;
		this.alphaOffset = alphaOffset;
		this.redOffset = redOffset;
		this.greenOffset = greenOffset;
		this.blueOffset = blueOffset;
	}

	static public function fromTint(tintColor:String, tintMultiplier:Float):ColorTransform {
		var color = tintColor == null ? 0 : Utils.hexStringToInt(tintColor);
		var r = (color >> 16) & 0xFF;
		var g = (color >> 8) & 0xFF;
		var b = color & 0xFF;
		var ct = new ColorTransform();
		ct.redMultiplier = 1 - tintMultiplier;
		ct.greenMultiplier = 1 - tintMultiplier;
		ct.blueMultiplier = 1 - tintMultiplier;
		ct.redOffset = Std.int(r * tintMultiplier);
		ct.greenOffset = Std.int(g * tintMultiplier);
		ct.blueOffset = Std.int(b * tintMultiplier);
		return ct;
	}

	static public function fromColor(color:String, alpha:Float = 1.0):ColorTransform {
		var color = Utils.hexStringToInt(color);
		var r = (color >> 16) & 0xFF;
		var g = (color >> 8) & 0xFF;
		var b = color & 0xFF;
		var ct = new ColorTransform();
		ct.alphaMultiplier = alpha;
		ct.redOffset = Std.int(r);
		ct.greenOffset = Std.int(g);
		ct.blueOffset = Std.int(b);
		return ct;
	}

	public static function lerp(c1:ColorTransform, c2:ColorTransform, t:Float, target:ColorTransform):ColorTransform {
		var ro = Std.int(Utils.lerp(c1.redOffset, c2.redOffset, t));
		var go = Std.int(Utils.lerp(c1.greenOffset, c2.greenOffset, t));
		var bo = Std.int(Utils.lerp(c1.blueOffset, c2.blueOffset, t));
		var ao = Std.int(Utils.lerp(c1.alphaOffset, c2.alphaOffset, t));
		var rm = Utils.lerp(c1.redMultiplier, c2.redMultiplier, t);
		var gm = Utils.lerp(c1.greenMultiplier, c2.greenMultiplier, t);
		var bm = Utils.lerp(c1.blueMultiplier, c2.blueMultiplier, t);
		var am = Utils.lerp(c1.alphaMultiplier, c2.alphaMultiplier, t);

		target.alphaMultiplier = am;
		target.redMultiplier = rm;
		target.greenMultiplier = gm;
		target.blueMultiplier = bm;
		target.redOffset = ro;
		target.greenOffset = go;
		target.blueOffset = bo;
		target.alphaOffset = ao;
		return target;
	}

	public function toJSON() {
		return [
			alphaMultiplier,
			redMultiplier,
			greenMultiplier,
			blueMultiplier,
			alphaOffset,
			redOffset,
			greenOffset,
			blueOffset
		];
	}
}
