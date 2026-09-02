package xfl;

import haxe.io.Bytes;
import haxe.io.BytesInput;
import haxe.io.BytesOutput;
import haxe.zip.Uncompress;

class DatDecoder {
	/**
	 * Decodes an  .dat file from a Bytes object.
	 * @param bytes The complete file content.
	 * @return A structure containing all decoded information.
	 * @throws String if the format is invalid or unsupported.
	 */
	public static function decodeImage(bytes:Bytes):ImageData {
		var input = new BytesInput(bytes);

		// --- Header -------------------------------------------------
		var b1 = input.readByte();
		var mediaType:DatMediaType = switch (b1) {
			case 3: BITMAP;
			default: throw "Invalid media type";
		};
		var depth = switch (input.readByte()) {
			case 3: 8;
			case 5: 16; // actually 32 bit
			default: throw "Invalid depth";
		};

		var rowLength = readUInt16LE(input); // decompressed bytes per row
		var width = readUInt16LE(input);
		var height = readUInt16LE(input);

		// RECT: 4 × 32‑bit little‑endian (x, y, width, height in twips)
		var rectX = readUInt32LE(input);
		var rectW = readUInt32LE(input);
		var rectY = readUInt32LE(input);
		var rectH = readUInt32LE(input);

		var flags = input.readByte(); // transparency?
		var hasTransparency = (flags & 1) != 0;

		var bpp = Std.int(rowLength / width);
		var rawDataHasTransparency = bpp == 4;

		// --- Palette (only for 8‑bit depth) -----------------------
		var palette:Array<{
			r:Int,
			g:Int,
			b:Int,
			a:Int
		}> = null;
		if (depth == 8) {
			palette = [];
			var paletteCount = readUInt16LE(input); // 1 … 256
			for (_ in 0...paletteCount) {
				var r = input.readByte();
				var g = input.readByte();
				var b = input.readByte();
				var a = rawDataHasTransparency ? input.readByte() : 0xFF;
				palette.push({
					r: r,
					g: g,
					b: b,
					a: a
				});
			}
		}

		// --- Compression flag --------------------------------------
		var compressed = input.readByte() != 0;

		// --- Read the raw / compressed data -----------------------
		var rawData:Bytes;
		if (compressed) {
			// Read all compressed chunks
			var chunkOutput = new BytesOutput();
			while (true) {
				var chunkSize = readUInt16LE(input);
				if (chunkSize == 0)
					break;
				var chunk = input.read(chunkSize);
				chunkOutput.write(chunk);
			}
			var compressedBytes = chunkOutput.getBytes();
			rawData = Uncompress.run(compressedBytes);
		} else {
			// Uncompressed: the rest of the file is the raw data
			rawData = input.readAll();
		}

		if (rawDataHasTransparency) {
			// ARGB -> RGBA
			var swapped = Bytes.alloc(rawData.length);
			var numPixels = Std.int(rawData.length / 4);
			for (i in 0...numPixels) {
				var offset = i * 4;
				swapped.set(offset, rawData.get(offset + 1));
				swapped.set(offset + 1, rawData.get(offset + 2));
				swapped.set(offset + 2, rawData.get(offset + 3));
				swapped.set(offset + 3, rawData.get(offset + 0));
			}
			rawData = swapped;
		}

		// For bitmaps, we can optionally verify the decompressed size
		if (mediaType == BITMAP) {
			var expectedSize = rowLength * height;
			if (rawData.length != expectedSize)
				throw 'Decompressed size mismatch: expected $expectedSize, got ${rawData.length}';
		}

		// --- Build result ------------------------------------------
		return {
			data: rawData,
			depth: depth,
			width: width,
			height: height,
			hasTransparency: rawDataHasTransparency,
			palette: palette,
			compressed: compressed,
		};
	}

	public static function decodeAudio(data:Bytes, sampleRate:Int, bitsPerSample:Int, channels:Int, sampleCount:Int, dataLength:Int):AudioData {
		if (isMP3(data)) {
			return {
				format: "mp3",
				data: data.sub(0, dataLength)
			}
		} else {
			return {
				format: "wav",
				data: buildWAV(data, sampleRate, bitsPerSample, channels)
			}
		}
	}

	static function isMP3(bytes:Bytes):Bool {
		if (bytes.length < 2)
			return false;
		return bytes.get(0) == 0xFF && (bytes.get(1) & 0xE0) == 0xE0;
	}

	static function buildWAV(pcm:Bytes, sampleRate:Int, bitsPerSample:Int, numChannels:Int):Bytes {
		var dataSize = pcm.length;
		var byteRate = Std.int(sampleRate * numChannels * bitsPerSample / 8);
		var blockAlign = Std.int(numChannels * bitsPerSample / 8);

		var header = Bytes.alloc(44);

		writeString(header, 0, "RIFF");
		writeIntLE(header, 4, 36 + dataSize); // ChunkSize
		writeString(header, 8, "WAVE");

		// fmt subchunk
		writeString(header, 12, "fmt ");
		writeIntLE(header, 16, 16); // Subchunk1Size
		writeShortLE(header, 20, 1); // PCM
		writeShortLE(header, 22, numChannels);
		writeIntLE(header, 24, sampleRate);
		writeIntLE(header, 28, byteRate);
		writeShortLE(header, 32, blockAlign);
		writeShortLE(header, 34, bitsPerSample);

		// data subchunk
		writeString(header, 36, "data");
		writeIntLE(header, 40, dataSize);

		// Combine header + PCM
		var wavBytes = Bytes.alloc(44 + dataSize);
		wavBytes.blit(0, header, 0, 44);
		wavBytes.blit(44, pcm, 0, dataSize);
		return wavBytes;
	}

	// --- Helpers for little endian ---

	static function writeString(b:Bytes, pos:Int, s:String) {
		for (i in 0...s.length)
			b.set(pos + i, s.charCodeAt(i));
	}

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

	static inline function readUInt16LE(input:BytesInput):Int {
		var b0 = input.readByte();
		var b1 = input.readByte();
		return (b1 << 8) | b0;
	}

	static inline function readUInt32LE(input:BytesInput):Int {
		var b0 = input.readByte();
		var b1 = input.readByte();
		var b2 = input.readByte();
		var b3 = input.readByte();
		return (b3 << 24) | (b2 << 16) | (b1 << 8) | b0;
	}
}

typedef ImageData = {
	depth:Int,
	width:Int,
	height:Int,
	hasTransparency:Bool,
	palette:Array<{
		r:Int,
		g:Int,
		b:Int,
		a:Int
	}>,
	compressed:Bool,
	data:Bytes,
}

typedef AudioData = {
	format:String,
	data:Bytes,
}

enum DatMediaType {
	BITMAP;
	AUDIO;
}
