package xfl;

import haxe.io.Bytes;
#if sys
import sys.io.File;

#endifclass BitmapEncoder {
	public static function encode(pixels:Bytes, width:Int, height:Int):Bytes {
		var inputBytesPerPixel = 4;
		var inputStride = width * inputBytesPerPixel;
		var outputBytesPerPixel = 4; // BGRA
		var outputStride = (width * outputBytesPerPixel + 3) & ~3;

		var dataSize = outputStride * height;
		var fileSize = 14 + 40 + dataSize;

		var bmp = Bytes.alloc(fileSize);

		// --- BITMAPFILEHEADER (14 bytes) ---
		writeString(bmp, 0, "BM");
		writeIntLE(bmp, 2, fileSize);
		writeIntLE(bmp, 10, 14 + 40); // bfOffBits (header size)

		// --- BITMAPINFOHEADER (40 bytes) ---
		writeIntLE(bmp, 14, 40); // biSize
		writeIntLE(bmp, 18, width);
		writeIntLE(bmp, 22, height);
		writeShortLE(bmp, 26, 1); // biPlanes
		writeShortLE(bmp, 28, outputBytesPerPixel * 8); // biBitCount
		writeIntLE(bmp, 34, dataSize); // biSizeImage

		for (y in 0...height) {
			var srcRow = y * inputStride;
			var dstRow = 54 + (height - 1 - y) * outputStride;

			for (x in 0...width) {
				var src = srcRow + x * inputBytesPerPixel;
				var dst = dstRow + x * outputBytesPerPixel;
				// RGBA -> BGRA
				bmp.set(dst + 0, pixels.get(src + 2)); // B
				bmp.set(dst + 1, pixels.get(src + 1)); // G
				bmp.set(dst + 2, pixels.get(src + 0)); // R
				// bmp.set(dst + 3, pixels.get(src + 3)); // A
			}

			// zero output padding
			for (i in width * outputBytesPerPixel...outputStride)
				bmp.set(dstRow + i, 0);
		}

		return bmp;
	}

	// --- Little endian helpers ---
	static function writeIntLE(b:Bytes, pos:Int, v:Int) {
		b.set(pos, v & 0xFF);
		b.set(pos + 1, (v >> 8) & 0xFF);
		b.set(pos + 2, (v >> 16) & 0xFF);
		b.set(pos + 3, (v >> 24) & 0xFF);
	}

	static function writeShortLE(b:Bytes, pos:Int, v:Int) {
		b.set(pos, v & 0xFF);
		b.set(pos + 1, (v >> 8) & 0xFF);
	}

	static function writeString(b:Bytes, pos:Int, s:String) {
		for (i in 0...s.length)
			b.set(pos + i, s.charCodeAt(i));
	}
}
