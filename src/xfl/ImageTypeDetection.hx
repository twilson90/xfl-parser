package xfl;

import haxe.io.Bytes;

enum ImageType {
	PNG;
	JPEG;
	GIF;
	BMP;
	TIFF;
	Unknown;
}

class ImageTypeDetection {
	static public function detect(data:Bytes):ImageType {
		if (isPNG(data))
			return PNG;
		if (isJPEG(data))
			return JPEG;
		if (isGIF(data))
			return GIF;
		if (isBMP(data))
			return BMP;
		if (isTIFF(data))
			return TIFF;
		return Unknown;
	}

	static public function detectMime(data:Bytes):String {
		var type = detect(data);
		return switch (type) {
			case PNG:
				"image/png";
			case JPEG:
				"image/jpeg";
			case GIF:
				"image/gif";
			case BMP:
				"image/bmp";
			case TIFF:
				"image/tiff";
			default:
				"image/unknown";
		}
	}

	static function isPNG(data:Bytes):Bool {
		return data.length >= 8 && data.get(0) == 0x89 && data.get(1) == 0x50 && data.get(2) == 0x4E && data.get(3) == 0x47 && data.get(4) == 0x0D
			&& data.get(5) == 0x0A && data.get(6) == 0x1A && data.get(7) == 0x0A;
	}

	static function isJPEG(data:Bytes):Bool {
		return data.length >= 3 && data.get(0) == 0xFF && data.get(1) == 0xD8 && data.get(2) == 0xFF;
	}

	static function isGIF(data:Bytes):Bool {
		if (data.length < 6)
			return false;
		var s = data.getString(0, 6);
		return s == "GIF87a" || s == "GIF89a";
	}

	static function isBMP(data:Bytes):Bool {
		return data.length >= 2 && data.get(0) == 0x42 && data.get(1) == 0x4D;
	}

	static function isTIFF(data:Bytes):Bool {
		if (data.length < 4)
			return false;
		return (data.get(0) == 0x49 && data.get(1) == 0x49 && data.get(2) == 0x2A && data.get(3) == 0x00)
			|| (data.get(0) == 0x4D && data.get(1) == 0x4D && data.get(2) == 0x00 && data.get(3) == 0x2A);
	}
}
