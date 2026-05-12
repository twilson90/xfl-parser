package xfl.core;

import xfl.core.Types;
import haxe.crypto.Md5;

class GradientFill extends Fill {
	public var matrix:Matrix = new Matrix();
	public var gradientType:GradientType = LINEAR;
	public var spreadMethod:SpreadMethod = PAD;
	public var interpolationMethod:InterpolationMethod = RGB;
	public var entries:Array<GradientEntry> = [];
	public var hash(get, never):String;

	public function new() {
		super(GRADIENT);
	}

	private function get_hash():String {
		return Md5.encode(_type + " " + matrix.toString() + " " + entries.map((entry) -> entry.hash).join(" "));
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			matrix: matrix,
			gradientType: gradientType,
			spreadMethod: spreadMethod,
			interpolationMethod: interpolationMethod,
			entries: entries,
		});
	}
}
