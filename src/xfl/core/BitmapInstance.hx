package xfl.core;

import xfl.core.Types;

class BitmapInstance extends Instance {
	public var bitmap(get, never):Bitmap;

	public function new(parent:Entity) {
		super(BITMAP_INSTANCE, parent);
	}

	private function get_bitmap():Bitmap {
		return cast document.getBitmap(libraryItemName);
	}
}
