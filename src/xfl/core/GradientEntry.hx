package xfl.core;

import xfl.core.Types;
import haxe.crypto.Md5;

class GradientEntry {
	public var color:String = "#000000";
	public var alpha:Float = 0.0;
	public var ratio:Float = 0.0;
	public var hash(get, never):String;

	private function get_hash():String {
		return Md5.encode(color + " " + alpha + " " + ratio);
	}

	public function new() {}

	public function toJSON() {
		return {
			color: color,
			alpha: alpha,
			ratio: ratio,
		};
	}
}
