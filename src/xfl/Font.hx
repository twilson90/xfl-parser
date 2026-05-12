package xfl;

import haxe.io.Bytes;
import haxe.io.BytesInput;
import haxe.io.BytesData;
import haxe.io.Path;
#if sys
import sys.io.File;
import sys.FileSystem;

#endif;
class Font {
	public static var cache:Map<String, Font> = new Map<String, Font>();
	private static var systemFontsLoaded:Bool = false;

	private var _tableOffsets:Map<String, TableOffset>;
	private var _bytes:Bytes;
	private var _data:FontData;

	public var path:String;
	public var bytes(get, never):Bytes;
	public var fullName:String = "";
	public var postScriptName:String = "";
	public var familyName:String = "";
	public var styleName:String = "";
	public var data(get, never):FontData;

	public static function fromPath(path:String) {
		return new Font(path);
	}

	public static function fromBytes(bytes:Bytes) {
		return new Font(null, bytes);
	}

	public static function getFont(fontName:String):Font {
		var font:Font;
		var key = fontName.toLowerCase();
		if (cache.exists(key)) {
			font = cache.get(key);
		} else if (FileSystem.exists(fontName)) {
			font = new Font(fontName);
		} else {
			font = findFont(fontName);
		}
		return font;
	}

	private function new(path:String, bytes:Bytes = null) {
		this.path = path;
		if (bytes != null) {
			this._bytes = bytes;
		}
		if (bytes == null && path != null && path != "") {
			bytes = File.getBytes(path);
		}
		var input = new BytesInput(bytes);
		input.bigEndian = true; // TTF is big-endian

		var tag = readTag(input);
		var ttcf = false;
		var baseOffset = 0;
		if (tag == "ttcf") {
			ttcf = true;
			var majorVersion = input.readUInt16();
			var minorVersion = input.readUInt16();
			var numFonts = input.readInt32();
			if (numFonts == 0)
				return;
			baseOffset = input.readInt32(); // first font
		}

		// ---- Offset Table ----
		input.position = baseOffset;
		var sfntVersion = input.readInt32(); // 0x00010000 or 'OTTO'
		var numTables = input.readUInt16();
		var searchRange = input.readUInt16();
		var entrySelector = input.readUInt16();
		var rangeShift = input.readUInt16();

		// ---- Table Directory ----
		_tableOffsets = new Map<String, TableOffset>();
		for (i in 0...numTables) {
			var tag = readTag(input); // 4-byte string
			var checksum = input.readInt32();
			var offset = input.readInt32();
			var length = input.readInt32();
			_tableOffsets.set(tag, {offset: offset, length: length});
		}

		parseName(bytes);

		if (fullName != "")
			cache.set(fullName.toLowerCase(), this);

		if (postScriptName != "")
			cache.set(postScriptName.toLowerCase(), this);

		if (path != null && path != "")
			cache.set(path, this);
	}

	public function get_bytes():Bytes {
		if (_bytes != null) {
			return _bytes;
		}
		return File.getBytes(path);
	}

	public function get_data():FontData {
		if (_data == null) {
			_data = new FontData(this);
		}
		return _data;
	}

	static function findFont(fontName:String) {
		var key = fontName.toLowerCase();
		if (!systemFontsLoaded) {
			systemFontsLoaded = true;
			var directories = getFontDirectories();
			for (dir in directories) {
				if (!FileSystem.exists(dir))
					continue;
				var files = FileSystem.readDirectory(dir);
				for (file in files) {
					var path = Path.join([dir, file]);
					if (!isFontFile(file))
						continue;
					var font = new Font(path);
				}
			}
		}
		return cache.get(key);
	}

	// -------------------------------------------------------------------------
	// Platform font directories
	// -------------------------------------------------------------------------
	static function getFontDirectories():Array<String> {
		var dirs = [];
		switch (Sys.systemName()) {
			case "Windows":
				var winDir = Sys.getEnv("SystemRoot");
				if (winDir != null)
					dirs.push(Path.join([winDir, "Fonts"]));
				var localAppData = Sys.getEnv("LOCALAPPDATA");
				if (localAppData != null)
					dirs.push(Path.join([localAppData, "Microsoft", "Windows", "Fonts"]));
			case "Mac":
				dirs.push("/System/Library/Fonts");
				dirs.push("/Library/Fonts");
				var home = Sys.getEnv("HOME");
				if (home != null)
					dirs.push(Path.join([home, "Library", "Fonts"]));
			case "Linux":
				dirs.push("/usr/share/fonts");
				dirs.push("/usr/local/share/fonts");
				var home = Sys.getEnv("HOME");
				if (home != null)
					dirs.push(Path.join([home, ".fonts"]));
			default:
		}
		return dirs;
	}

	static function isFontFile(path:String):Bool {
		var ext = Path.extension(path).toLowerCase();
		return ext == "ttf" || ext == "otf" || ext == "ttc";
	}

	static function readTag(input:BytesInput):String {
		return String.fromCharCode(input.readByte()) + String.fromCharCode(input.readByte()) + String.fromCharCode(input.readByte())
			+ String.fromCharCode(input.readByte());
	}

	static function decodeNameBytes(bytes:Bytes, platformID:Int, encodingID:Int):String {
		var str = "";
		for (i in 0...Std.int(bytes.length / 2)) {
			var high = bytes.get(i * 2);
			var low = bytes.get(i * 2 + 1);
			str += String.fromCharCode((high << 8) | low);
		}
		return str;
	}

	function parseName(bytes:Bytes) {
		var info = _tableOffsets.get("name");
		var input = new BytesInput(bytes);
		input.bigEndian = true;
		input.position = info.offset;
		var format = input.readUInt16(); // should be 0
		var count = input.readUInt16();
		var stringOffset = input.readUInt16(); // offset from start of name table to strings

		for (i in 0...count) {
			var platformID = input.readUInt16();
			var encodingID = input.readUInt16();
			var languageID = input.readUInt16();
			var nameID = input.readUInt16();
			var length = input.readUInt16();
			var offset = input.readUInt16();

			var oldPos = input.position;
			input.position = info.offset + stringOffset + offset;
			var nameBytes = input.read(length);
			var nameString:String = "";
			switch (platformID) {
				case 0, 3:
					nameString = decodeUTF16BE(nameBytes);
				case 1:
					nameString = decodeMacRoman(nameBytes);
				default:
					nameString = "";
			}
			input.position = oldPos;

			switch (nameID) {
				case 1:
					familyName = nameString;
				case 2:
					styleName = nameString;
				case 4:
					fullName = nameString;
				case 6:
					postScriptName = nameString;
			}
		}
	}

	public static function decodeMacRoman(bytes:Bytes):String {
		var s = new StringBuf();
		for (i in 0...bytes.length) {
			s.addChar(bytes.get(i));
		}
		return s.toString();
	}

	public static function decodeUTF16BE(bytes:Bytes):String {
		var len = bytes.length;
		if ((len & 1) != 0)
			throw "Invalid UTF-16BE byte length";

		var out = new StringBuf();
		var i = 0;

		while (i < len) {
			var hi = bytes.get(i++);
			var lo = bytes.get(i++);
			var code = (hi << 8) | lo;

			// Handle surrogate pairs
			if (code >= 0xD800 && code <= 0xDBFF) {
				if (i + 1 >= len)
					throw "Truncated surrogate pair";

				var hi2 = bytes.get(i++);
				var lo2 = bytes.get(i++);
				var low = (hi2 << 8) | lo2;

				if (low < 0xDC00 || low > 0xDFFF) {
					throw "Invalid UTF-16 surrogate pair";
				}

				var full = 0x10000 + (((code - 0xD800) << 10) | (low - 0xDC00));
				out.addChar(full);
			} else {
				out.addChar(code);
			}
		}

		return out.toString();
	}
}

@:access(xfl.Font)
class FontData {
	private var font:Font;

	public var unitsPerEm:Int;
	public var ascent:Int;
	public var descent:Int;
	public var lineGap:Int;
	public var numGlyphs:Int;
	public var numHMetrics:Int;
	public var advanceWidths:Array<Int>; // index = glyph id
	public var leftSideBearings:Array<Int>; // index = glyph id
	public var cmap:Map<Int, Int>; // char code -> glyph id
	public var kerning:Map<Int, Map<Int, Int>>;

	public function new(font:Font) {
		this.font = font;
		var bytes = font.bytes;
		parseHead(bytes);
		parseMaxp(bytes);
		parseHhea(bytes);
		parseHmtx(bytes);
		parseCmap(bytes);
		parseKern(bytes);
	}

	function parseHead(bytes:Bytes) {
		var info = font._tableOffsets.get("head");
		var input = new BytesInput(bytes, info.offset, info.length);
		input.bigEndian = true;
		input.readInt32(); // version
		input.readInt32(); // fontRevision
		input.readInt32(); // checkSumAdjustment
		input.readInt32(); // magicNumber
		input.readUInt16(); // flags
		unitsPerEm = input.readUInt16();
		// skip rest (we don't need other fields for basic metrics)
	}

	function parseMaxp(bytes:Bytes) {
		var info = font._tableOffsets.get("maxp");
		var input = new BytesInput(bytes, info.offset, info.length);
		input.bigEndian = true;
		var version = input.readInt32();
		numGlyphs = input.readUInt16();
	}

	function parseHhea(bytes:Bytes) {
		var info = font._tableOffsets.get("hhea");
		var input = new BytesInput(bytes, info.offset, info.length);
		input.bigEndian = true;
		input.readInt32(); // version
		ascent = input.readInt16();
		descent = input.readInt16();
		lineGap = input.readInt16();
		input.readInt16(); // advanceWidthMax
		input.readInt16(); // minLeftSideBearing
		input.readInt16(); // minRightSideBearing
		input.readInt16(); // xMaxExtent
		input.readInt16(); // caretSlopeRise
		input.readInt16(); // caretSlopeRun
		input.readInt16(); // caretOffset
		input.readInt16(); // reserved
		input.readInt16(); // reserved
		input.readInt16(); // reserved
		input.readInt16(); // reserved
		input.readInt16(); // metricDataFormat
		numHMetrics = input.readUInt16();
	}

	function parseHmtx(bytes:Bytes) {
		var info = font._tableOffsets.get("hmtx");
		var input = new BytesInput(bytes, info.offset, info.length);
		input.bigEndian = true;

		advanceWidths = [];
		leftSideBearings = [];

		// First part: numberOfHMetrics entries with advance and lsb
		for (i in 0...numHMetrics) {
			var adv = input.readUInt16();
			var lsb = input.readInt16();
			advanceWidths.push(adv);
			leftSideBearings.push(lsb);
		}

		// Second part: left side bearings for remaining glyphs
		var remaining = numGlyphs - numHMetrics;
		for (i in 0...remaining) {
			var lsb = input.readInt16();
			// advance width is the last advance from first part
			advanceWidths.push(advanceWidths[numHMetrics - 1]);
			leftSideBearings.push(lsb);
		}
	}

	function parseCmap(bytes:Bytes) {
		var info = font._tableOffsets.get("cmap");
		var input = new BytesInput(bytes, info.offset, info.length);
		input.bigEndian = true;

		var version = input.readUInt16(); // should be 0
		var numSubtables = input.readUInt16();

		// Find a suitable subtable (Windows Unicode BMP: platform=3, encoding=1)
		var subtableOffset = 0;
		var subtableFormat = 0;
		for (i in 0...numSubtables) {
			var platformID = input.readUInt16();
			var encodingID = input.readUInt16();
			var offset = input.readInt32();
			if (platformID == 3 && encodingID == 1) { // Windows Unicode BMP
				subtableOffset = offset;
				break;
			}
		}
		if (subtableOffset == 0) {
			// Fallback: try platform 0 encoding 3 (Unicode 2.0)
			// For simplicity we just create an empty cmap.
			cmap = new Map();
			return;
		}

		// Seek to subtable
		input = new BytesInput(bytes, info.offset + subtableOffset, info.length - subtableOffset);
		input.bigEndian = true;

		subtableFormat = input.readUInt16();
		if (subtableFormat != 4) {
			// Only format 4 is implemented
			cmap = new Map();
			return;
		}

		var length = input.readUInt16();
		var language = input.readUInt16();
		var segCountX2 = input.readUInt16();
		var segCount = segCountX2 >> 1;
		var searchRange = input.readUInt16();
		var entrySelector = input.readUInt16();
		var rangeShift = input.readUInt16();

		// Read endCode array (segCount values)
		var endCode = [];
		for (i in 0...segCount) {
			endCode.push(input.readUInt16());
		}
		input.readUInt16(); // reservedPad

		// Read startCode array (segCount values)
		var startCode = [];
		for (i in 0...segCount) {
			startCode.push(input.readUInt16());
		}

		// Read idDelta array (segCount values)
		var idDelta = [];
		for (i in 0...segCount) {
			idDelta.push(input.readInt16());
		}

		// Read idRangeOffset array (segCount values)
		var idRangeOffset = [];
		for (i in 0...segCount) {
			idRangeOffset.push(input.readUInt16());
		}

		// The glyphIdArray follows (size = length - current offset)
		var glyphIdArray = [];
		var pos = input.position;
		var remainingBytes = length - pos;
		while (remainingBytes >= 2) {
			glyphIdArray.push(input.readUInt16());
			remainingBytes -= 2;
		}

		// Build mapping
		cmap = new Map();
		for (seg in 0...segCount) {
			var start = startCode[seg];
			var end = endCode[seg];
			var delta = idDelta[seg];
			var rangeOffset = idRangeOffset[seg];

			for (c in start...end + 1) {
				if (c == 0xFFFF)
					break;

				var gid:Int;
				if (rangeOffset == 0) {
					// Use delta
					gid = (c + delta) & 0xFFFF;
				} else {
					// Use glyphIdArray
					var index = Std.int(rangeOffset / 2) + (c - start) - (segCount - seg);
					if (index >= 0 && index < glyphIdArray.length) {
						gid = glyphIdArray[index];
						if (gid != 0)
							gid = (gid + delta) & 0xFFFF;
					} else {
						gid = 0; // .notdef
					}
				}
				cmap.set(c, gid);
			}
		}
	}

	// kern table (format 0 only)
	function parseKern(bytes:Bytes) {
		kerning = new Map();
		var info = font._tableOffsets.get("kern");
		if (info == null)
			return;

		var input = new BytesInput(bytes, info.offset, info.length);
		input.bigEndian = true;

		var version = input.readUInt16(); // should be 0
		var nSubtables = input.readUInt16();

		for (t in 0...nSubtables) {
			var subVersion = input.readUInt16();
			var length = input.readUInt16();
			var coverage = input.readUInt16();

			// Check if horizontal (bit 0 set) and not minimum (bit 1 not set) and format 0 (bits 8-15 = 0)
			if ((coverage & 0x0001) == 0)
				continue; // not horizontal
			if ((coverage & 0x0002) != 0)
				continue; // minimum values (ignore)
			if ((coverage >> 8) != 0)
				continue; // not format 0

			var nPairs = input.readUInt16();
			var searchRange = input.readUInt16();
			var entrySelector = input.readUInt16();
			var rangeShift = input.readUInt16();

			for (p in 0...nPairs) {
				var left = input.readUInt16();
				var right = input.readUInt16();
				var value = input.readInt16();
				if (!kerning.exists(left))
					kerning.set(left, new Map());
				kerning.get(left).set(right, value);
			}
		}
	}
}

typedef TableOffset = {offset:Int, length:Int}
