package xfl.core;

import haxe.io.Bytes;
import xfl.DatDecoder;
import xfl.PNGEncoder;
import xfl.core.Types;
#if sys
import sys.FileSystem;
import sys.io.File;
#end

class Bitmap extends Media {
	public var width:Int = 0;
	public var height:Int = 0;

	public function new(document:Document) {
		super(BITMAP, document);
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			width: width,
			height: height,
		});
	}

	override function _recover() {
		#if sys
		var bytes = File.getBytes(binDataPath);
		if (isJPEG(bytes)) {
			_data = bytes.sub(0, bytes.length - 16);
			_mime = "image/jpeg";
		} else {
			try {
				var binData = DatDecoder.decodeImage(bytes);
				var bmpData = PNGEncoder.encode(binData.data, binData.width, binData.height, binData.hasTransparency, 8);
				// var bmpData = BitmapEncoder.encode(binData.data, binData.width, binData.height);
				_data = bmpData;
				_mime = "image/png";
			} catch (e) {
				trace("Error decoding image:", binDataPath, href);
			}
		}
		#end
	}

	private static function isJPEG(bytes:Bytes):Bool {
		return bytes.length >= 3 && bytes.get(0) == 0xFF && bytes.get(1) == 0xD8 && bytes.get(2) == 0xFF && bytes.get(3) == 0xE0;
	}
}
