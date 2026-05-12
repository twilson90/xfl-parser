package xfl;

import haxe.io.Bytes;
import haxe.io.BytesBuffer;
import haxe.zip.Compress;

class PNGEncoder {
	// ----------------------------------------------------------------------------
	// Public API
	// ----------------------------------------------------------------------------
	public static function encode(pixels:Bytes, width:Int, height:Int, isTransparent:Bool, compression:Int = 0):Bytes {
		var bpp = (isTransparent) ? 4 : 3;
		var expectedSize = width * height * bpp;
		if (pixels.length != expectedSize)
			throw "Pixel data size mismatch";

		var swapped = Bytes.alloc(pixels.length);
		var numPixels = Std.int(pixels.length / bpp);

		// 1. Build raw image data: each scanline preceded by filter byte (0 = none)
		var rawBuf = new BytesBuffer();
		var rowLen = width * bpp;
		var pos = 0;
		for (_ in 0...height) {
			rawBuf.addByte(0); // filter type 0
			for (i in 0...rowLen)
				rawBuf.addByte(pixels.get(pos + i));
			pos += rowLen;
		}
		var rawData = rawBuf.getBytes();
		var idatData:Bytes = null;
		if (compression == 0) {
			// 2. Compress raw data with Zlib (header + stored DEFLATE blocks + Adler‑32)
			var zlibHeader = Bytes.ofHex("7801"); // CM=8, CINFO=7, FCHECK=1
			var deflateData = deflateStored(rawData);
			var adler = adler32(rawData);
			var idatBuf = new BytesBuffer();
			idatBuf.addBytes(zlibHeader, 0, zlibHeader.length);
			idatBuf.addBytes(deflateData, 0, deflateData.length);
			addInt32ToBuffer(idatBuf, adler);
			idatData = idatBuf.getBytes();
		} else {
			idatData = Compress.run(rawData, 8);
		}

		// 3. Assemble PNG
		var png = new BytesBuffer();
		// PNG signature
		var sig = Bytes.ofHex("89504e470d0a1a0a");
		png.addBytes(sig, 0, sig.length);

		// IHDR chunk
		var ihdrBuf = new BytesBuffer();
		addInt32ToBuffer(ihdrBuf, width);
		addInt32ToBuffer(ihdrBuf, height);
		ihdrBuf.addByte(8); // bit depth
		ihdrBuf.addByte((isTransparent) ? 6 : 2); // colour type
		ihdrBuf.addByte(0); // compression method (0 = deflate)
		ihdrBuf.addByte(0); // filter method (0 = none)
		ihdrBuf.addByte(0); // interlace method (0 = no interlace)
		writeChunk(png, "IHDR", ihdrBuf.getBytes());

		// IDAT chunk
		writeChunk(png, "IDAT", idatData);

		// IEND chunk
		writeChunk(png, "IEND", Bytes.alloc(0));

		return png.getBytes();
	}

	// ----------------------------------------------------------------------------
	// PNG chunk helpers
	// ----------------------------------------------------------------------------
	static function writeChunk(buf:BytesBuffer, type:String, data:Bytes):Void {
		// length
		addInt32ToBuffer(buf, data.length);
		// chunk type
		var typeBytes = Bytes.ofString(type);
		buf.addBytes(typeBytes, 0, 4);
		// chunk data
		buf.addBytes(data, 0, data.length);
		// CRC (over type + data)
		var crc = updateCRC(0xFFFFFFFF, typeBytes, 0, 4);
		crc = updateCRC(crc, data, 0, data.length);
		crc ^= 0xFFFFFFFF;
		addInt32ToBuffer(buf, crc);
	}

	// ----------------------------------------------------------------------------
	// Helpers for writing big-endian integers
	// ----------------------------------------------------------------------------
	static inline function addInt32ToBuffer(buf:BytesBuffer, v:Int):Void {
		buf.addByte((v >>> 24) & 0xFF);
		buf.addByte((v >>> 16) & 0xFF);
		buf.addByte((v >>> 8) & 0xFF);
		buf.addByte(v & 0xFF);
	}

	// ----------------------------------------------------------------------------
	// CRC‑32 (ITU V.42, same as PNG uses)
	// ----------------------------------------------------------------------------
	static var crcTable:Array<Int> = null;

	static function initCRC():Void {
		crcTable = [];
		for (i in 0...256) {
			var c = i;
			for (_ in 0...8) {
				c = if ((c & 1) != 0) (c >>> 1) ^ 0xEDB88320 else (c >>> 1);
			}
			crcTable[i] = c;
		}
	}

	static function updateCRC(crc:Int, data:Bytes, offset:Int, len:Int):Int {
		if (crcTable == null)
			initCRC();
		var end = offset + len;
		for (i in offset...end) {
			crc = (crc >>> 8) ^ crcTable[(crc ^ data.get(i)) & 0xFF];
		}
		return crc;
	}

	// ----------------------------------------------------------------------------
	// Adler‑32 (used by Zlib)
	// ----------------------------------------------------------------------------
	static function adler32(data:Bytes):Int {
		var s1 = 1, s2 = 0;
		for (i in 0...data.length) {
			s1 = (s1 + (data.get(i) & 0xFF)) % 65521;
			s2 = (s2 + s1) % 65521;
		}
		return (s2 << 16) | s1;
	}

	// ----------------------------------------------------------------------------
	// DEFLATE: stored (uncompressed) blocks, maximum block size 65535 bytes
	// ----------------------------------------------------------------------------
	static function deflateStored(data:Bytes):Bytes {
		var buf = new BytesBuffer();
		var pos = 0;
		var remaining = data.length;
		while (remaining > 0) {
			var blockSize = remaining > 65535 ? 65535 : remaining;
			var bfinal = (blockSize == remaining) ? 1 : 0;
			// block header: BFINAL (bit0) + BTYPE=00 (bits1-2)
			buf.addByte(bfinal);
			// LEN and NLEN (little‑endian, 16‑bit)
			var len = blockSize;
			var nlen = (~len) & 0xFFFF;
			buf.addByte(len & 0xFF);
			buf.addByte((len >> 8) & 0xFF);
			buf.addByte(nlen & 0xFF);
			buf.addByte((nlen >> 8) & 0xFF);
			// data
			for (i in 0...blockSize)
				buf.addByte(data.get(pos + i));
			pos += blockSize;
			remaining -= blockSize;
			if (bfinal == 1)
				break;
		}
		return buf.getBytes();
	}
}
