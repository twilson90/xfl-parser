package xfl;

import haxe.io.Bytes;
import haxe.io.BytesBuffer;
import haxe.zip.Compress;

/**
 * Encodes raw pixel data into a PNG file.
 * Input pixels must be in row‑major order, either RGB (3 bytes per pixel) or RGBA (4 bytes per pixel).
 */
class PNGEncoder {
	// PNG signature bytes
	static var SIGNATURE = Bytes.ofString("\u0089PNG\r\n\u001a\n");

	/**
	 * Encodes raw pixel data into a PNG image.
	 * @param pixels  Flat array of pixel bytes (R,G,B,[A]) in row‑major order.
	 * @param width   Image width in pixels.
	 * @param height  Image height in pixels.
	 * @param hasAlpha Whether the input includes an alpha channel (RGBA). Default false (RGB).
	 * @return        A Bytes object containing the complete PNG file.
	 */
	public static function encode(pixels:Bytes, width:Int, height:Int, hasAlpha:Bool = false, compression:Int = 8):Bytes {
		var bytesPerPixel = hasAlpha ? 4 : 3;
		var expectedLen = width * height * bytesPerPixel;
		if (pixels.length != expectedLen)
			throw 'Invalid pixel data length: expected $expectedLen, got ${pixels.length}';

		// ----- Prepare filtered scanlines (filter type 0 = None) -----
		var scanlineLen = width * bytesPerPixel;
		var filtered = new BytesBuffer();
		for (y in 0...height) {
			// Filter type byte (0 for None)
			filtered.addByte(0);
			// Raw pixel data for this row
			var offset = y * scanlineLen;
			filtered.addBytes(pixels, offset, scanlineLen);
		}

		// ----- Compress the filtered data with zlib -----
		var compressed = Compress.run(filtered.getBytes(), compression); // compression level 8 (good balance)

		// ----- Build PNG file -----
		var out = new BytesBuffer();

		// Write signature
		out.addBytes(SIGNATURE, 0, SIGNATURE.length);

		// Write IHDR chunk
		writeChunk(out, "IHDR", buildIHDR(width, height, hasAlpha));

		// Write IDAT chunk(s) – split into 65535‑byte max chunks
		var maxChunkSize = 65535;
		var offset = 0;
		while (offset < compressed.length) {
			var size = Std.int(Math.min(maxChunkSize, compressed.length - offset));
			var chunkData = compressed.sub(offset, size);
			writeChunk(out, "IDAT", chunkData);
			offset += size;
		}

		// Write IEND chunk
		writeChunk(out, "IEND", Bytes.alloc(0));

		return out.getBytes();
	}

	// -----------------------------------------------------------------
	// Helper: build IHDR chunk data (13 bytes)
	// -----------------------------------------------------------------
	static function buildIHDR(width:Int, height:Int, hasAlpha:Bool):Bytes {
		var buf = new BytesBuffer();
		writeInt32(buf, width);
		writeInt32(buf, height);
		buf.addByte(8); // bit depth
		buf.addByte(hasAlpha ? 6 : 2); // color type: 2=RGB, 6=RGBA
		buf.addByte(0); // compression method (deflate)
		buf.addByte(0); // filter method (adaptive)
		buf.addByte(0); // interlace method (none)
		return buf.getBytes();
	}

	// -----------------------------------------------------------------
	// Helper: write a PNG chunk (length, type, data, CRC)
	// -----------------------------------------------------------------
	static function writeChunk(out:BytesBuffer, type:String, data:Bytes):Void {
		// Length (4 bytes, big‑endian)
		writeInt32(out, data.length);
		// Type (4 bytes)
		for (i in 0...4)
			out.addByte(type.charCodeAt(i));
		// Data
		out.addBytes(data, 0, data.length);
		// CRC (of type + data)
		var crc = computeCRC(type, data);
		writeInt32(out, crc);
	}

	// -----------------------------------------------------------------
	// CRC32 implementation (PNG uses ISO/IEC 8802-3:1989 polynomial)
	// -----------------------------------------------------------------
	static var crcTable:Array<Int> = null;

	static function initCRCTable():Void {
		crcTable = [];
		for (n in 0...256) {
			var c = n;
			for (k in 0...8) {
				c = (c & 1) != 0 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
			}
			crcTable[n] = c;
		}
	}

	static function computeCRC(type:String, data:Bytes):Int {
		if (crcTable == null)
			initCRCTable();

		var crc = 0xffffffff;
		// Update with type bytes
		for (i in 0...4) {
			crc = crcTable[(crc ^ type.charCodeAt(i)) & 0xff] ^ (crc >>> 8);
		}
		// Update with data bytes
		for (i in 0...data.length) {
			crc = crcTable[(crc ^ data.get(i)) & 0xff] ^ (crc >>> 8);
		}
		return crc ^ 0xffffffff;
	}

	// -----------------------------------------------------------------
	// Write a 32‑bit integer in big‑endian order
	// -----------------------------------------------------------------
	static inline function writeInt32(buf:BytesBuffer, v:Int):Void {
		buf.addByte((v >>> 24) & 0xff);
		buf.addByte((v >>> 16) & 0xff);
		buf.addByte((v >>> 8) & 0xff);
		buf.addByte(v & 0xff);
	}
}
