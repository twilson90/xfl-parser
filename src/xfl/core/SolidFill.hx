package xfl.core;

import xfl.core.Types;
import xfl.core.GradientFill;
import xfl.core.GradientEntry;

class SolidFill extends Fill {
	public var color:String;
	public var alpha:Float;

	public function new(color:String = "#000000", alpha:Float = 1.0) {
		super(SOLID);
		this.color = color;
		this.alpha = alpha;
	}

	override public function copy():SolidFill {
		return new SolidFill(color, alpha);
	}

	override public function fade(alpha:Float) {
		this.alpha *= alpha;
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			color: color,
			alpha: alpha,
		});
	}

	public function lerp(f2:SolidFill, t:Float) {
		color = Utils.lerpColor(color, f2.color, t);
		alpha = Utils.lerp(alpha, f2.alpha, t);
		return this;
	}

	public function toGradientFill(gf:GradientFill) {
		gf = gf.copy();
		for (e in gf.entries) {
			e.color = color;
			e.alpha = alpha;
		}
		return gf;
	}
}
