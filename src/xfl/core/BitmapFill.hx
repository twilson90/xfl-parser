package xfl.core;

import xfl.core.Types;

class BitmapFill extends Fill {
	public var matrix:Matrix;
	public var bitmapPath:String;

	public function new(matrix:Matrix = null, bitmapPath:String = "") {
		super(BITMAP);
		this.matrix = matrix != null ? matrix : new Matrix();
		this.bitmapPath = bitmapPath;
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			matrix: matrix,
			bitmapPath: bitmapPath,
		});
	}
}
