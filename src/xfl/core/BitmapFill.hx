package xfl.core;

import xfl.core.Types;
import haxe.crypto.Md5;

class BitmapFill extends Fill {
	public var matrix:Matrix = new Matrix();
	public var bitmapPath:String;
	public var hash(get, never):String;

	public function new() {
		super(BITMAP);
	}

	private function get_hash():String {
		return Md5.encode(bitmapPath + " " + matrix.a + " " + matrix.b + " " + matrix.c + " " + matrix.d + " " + matrix.tx + " " + matrix.ty);
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			matrix: matrix,
			bitmapPath: bitmapPath,
		});
	}
}
