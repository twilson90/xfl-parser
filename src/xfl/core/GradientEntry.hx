package xfl.core;

import xfl.core.Types;

class GradientEntry {
	public var color:String = "#000000";
	public var alpha:Float = 0.0;
	public var ratio:Float = 0.0;

	public function new(color:String = "#000000", alpha:Float = 0.0, ratio:Float = 0.0) {
		this.color = color;
		this.alpha = alpha;
		this.ratio = ratio;
	}

	public function copy() {
		return new GradientEntry(color, alpha, ratio);
	}

	public function toJSON() {
		return {
			color: color,
			alpha: alpha,
			ratio: ratio,
		};
	}
}
