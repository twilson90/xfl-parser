package xfl.text;

import haxe.ds.IntMap;
import haxe.io.Bytes;
import haxe.io.BytesInput;

@:access(xfl.text.Font)
class FontData {
	private var font:Font;

	public var cff:CFF;
	public var isCFF:Bool = false;

	// head
	public var unitsPerEm:Int;
	public var indexToLocFormat:Int;
	public var xMin:Int;
	public var yMin:Int;
	public var xMax:Int;
	public var yMax:Int;
	public var macStyle:Int;

	// maxp
	public var numGlyphs:Int;

	// hhea
	public var ascent:Int;
	public var descent:Int;
	public var lineGap:Int;
	public var numHMetrics:Int;

	// hmtx
	public var advanceWidths:Array<Int> = [];
	public var leftSideBearings:Array<Int> = [];

	// cmap
	public var cmap:Map<Int, Int> = new Map();

	// kern
	public var kerning:Map<Int, Map<Int, Int>> = new Map();

	// loca + glyf
	public var loca:Array<Int> = [];
	public var glyfOffset:Int = 0;
	public var glyfLength:Int = 0;

	// OS/2
	public var typoAscender:Int = 0;
	public var typoDescender:Int = 0;
	public var typoLineGap:Int = 0;
	public var winAscent:Int = 0;
	public var winDescent:Int = 0;
	public var hasOS2:Bool = false;

	private var glyphCache:IntMap<Glyph> = new IntMap();

	public function new(font:Font) {
		this.font = font;
		var bytes = font.bytes;

		parseHead(bytes);
		parseMaxp(bytes);
		parseHhea(bytes);
		parseOS2(bytes);
		parseHmtx(bytes);
		parseCmap(bytes);
		parseKern(bytes);
		parseLoca(bytes);
		parseCFF(bytes);
	}

	// ------------------------------------------------------------------
	// head
	// ------------------------------------------------------------------

	private function parseHead(bytes:Bytes):Void {
		var info = font._tableOffsets.get("head");
		if (info == null)
			throw "FontData: missing head table";

		var input = new BytesInput(bytes);
		input.bigEndian = true;
		input.position = info.offset;

		input.readInt32(); // version (Fixed 0x00010000)
		input.readInt32(); // fontRevision
		input.readInt32(); // checkSumAdjustment
		var magic = input.readInt32();
		if (magic != 0x5F0F3CF5)
			throw "FontData: bad head magic 0x" + StringTools.hex(magic, 8);

		input.readUInt16(); // flags
		unitsPerEm = input.readUInt16();
		if (unitsPerEm <= 0)
			throw "FontData: invalid unitsPerEm " + unitsPerEm;

		input.position += 16; // created, modified (LONGDATETIME)

		xMin = input.readInt16();
		yMin = input.readInt16();
		xMax = input.readInt16();
		yMax = input.readInt16();

		macStyle = input.readUInt16();
		input.readUInt16(); // lowestRecPPEM
		input.readInt16(); // fontDirectionHint
		indexToLocFormat = input.readInt16();
		// glyphDataFormat follows

		if (indexToLocFormat != 0 && indexToLocFormat != 1)
			throw "FontData: invalid indexToLocFormat " + indexToLocFormat;
	}

	// ------------------------------------------------------------------
	// maxp
	// ------------------------------------------------------------------

	private function parseMaxp(bytes:Bytes):Void {
		var info = font._tableOffsets.get("maxp");
		if (info == null)
			throw "FontData: missing maxp table";

		var input = new BytesInput(bytes);
		input.bigEndian = true;
		input.position = info.offset;

		input.readInt32(); // version
		numGlyphs = input.readUInt16();
	}

	// ------------------------------------------------------------------
	// hhea
	// ------------------------------------------------------------------

	private function parseHhea(bytes:Bytes):Void {
		var info = font._tableOffsets.get("hhea");
		if (info == null)
			throw "FontData: missing hhea table";

		var input = new BytesInput(bytes);
		input.bigEndian = true;
		input.position = info.offset;

		input.readInt32(); // version
		ascent = input.readInt16();
		descent = input.readInt16();
		lineGap = input.readInt16();

		input.position += 24; // skip the rest of the hhea metrics
		numHMetrics = input.readUInt16();
	}

	private function parseOS2(bytes:Bytes):Void {
		var info = font._tableOffsets.get("OS/2");
		if (info == null)
			return;

		var input = new BytesInput(bytes);
		input.bigEndian = true;
		input.position = info.offset + 68; // sTypoAscender is at byte 68

		typoAscender = input.readInt16();
		typoDescender = input.readInt16(); // negative
		typoLineGap = input.readInt16();
		winAscent = input.readUInt16(); // usWinAscent (74)
		winDescent = input.readUInt16(); // usWinDescent (76)
		hasOS2 = true;
	}

	// ------------------------------------------------------------------
	// hmtx
	// ------------------------------------------------------------------

	private function parseHmtx(bytes:Bytes):Void {
		var info = font._tableOffsets.get("hmtx");
		if (info == null)
			throw "FontData: missing hmtx table";

		var input = new BytesInput(bytes);
		input.bigEndian = true;
		input.position = info.offset;

		advanceWidths = [];
		leftSideBearings = [];

		var lastAdvance = 0;
		for (i in 0...numHMetrics) {
			lastAdvance = input.readUInt16();
			advanceWidths.push(lastAdvance);
			leftSideBearings.push(input.readInt16());
		}
		for (i in numHMetrics...numGlyphs) {
			advanceWidths.push(lastAdvance);
			leftSideBearings.push(input.readInt16());
		}
	}

	// ------------------------------------------------------------------
	// cmap
	// ------------------------------------------------------------------

	private function parseCmap(bytes:Bytes):Void {
		cmap = new Map();

		var info = font._tableOffsets.get("cmap");
		if (info == null)
			return;

		var input = new BytesInput(bytes);
		input.bigEndian = true;
		input.position = info.offset;

		input.readUInt16(); // version
		var numSubtables = input.readUInt16();

		// Pick one subtable. Preference:
		//   3 = Windows UCS-4 (format 12)  — full Unicode
		//   2 = Windows BMP   (format 4)   — BMP-only
		//   1 = Unicode       (format 4/12)
		var chosenOffset = -1;
		var chosenFormat = -1;
		var chosenPriority = -1;

		for (i in 0...numSubtables) {
			var platformID = input.readUInt16();
			var encodingID = input.readUInt16();
			var offset = input.readInt32();

			var absolute = info.offset + offset;
			var format = readU16At(bytes, absolute);

			var priority = -1;
			if (platformID == 3 && encodingID == 10 && format == 12)
				priority = 3;
			else if (platformID == 3 && encodingID == 1 && format == 4)
				priority = 2;
			else if (platformID == 0 && (format == 4 || format == 12))
				priority = 1;
			else
				continue;

			if (priority > chosenPriority) {
				chosenPriority = priority;
				chosenOffset = absolute;
				chosenFormat = format;
			}
		}

		if (chosenOffset < 0)
			return;

		input.position = chosenOffset;
		switch (chosenFormat) {
			case 4:
				parseCmapFormat4(input, bytes);
			case 12:
				parseCmapFormat12(input);
		}
	}

	private function parseCmapFormat4(input:BytesInput, bytes:Bytes):Void {
		input.readUInt16(); // format
		input.readUInt16(); // length
		input.readUInt16(); // language
		var segCountX2 = input.readUInt16();
		var segCount = segCountX2 >> 1;
		input.readUInt16(); // searchRange
		input.readUInt16(); // entrySelector
		input.readUInt16(); // rangeShift

		var endCodes = new Array<Int>();
		for (i in 0...segCount)
			endCodes.push(input.readUInt16());

		input.readUInt16(); // reservedPad

		var startCodes = new Array<Int>();
		for (i in 0...segCount)
			startCodes.push(input.readUInt16());

		var idDeltas = new Array<Int>();
		for (i in 0...segCount)
			idDeltas.push(input.readInt16());

		// Remember where the idRangeOffset array starts. The spec defines
		// idRangeOffset[i] as a byte offset from its OWN slot in this array,
		// so we need this absolute position to resolve glyph lookups.
		var idRangeOffsetBase = input.position;
		var idRangeOffsets = new Array<Int>();
		for (i in 0...segCount)
			idRangeOffsets.push(input.readUInt16());

		for (seg in 0...segCount) {
			var start = startCodes[seg];
			var end = endCodes[seg];
			if (start == 0xFFFF)
				continue;

			var delta = idDeltas[seg];
			var rangeOffset = idRangeOffsets[seg];

			for (cp in start...(end + 1)) {
				if (cp == 0xFFFF)
					continue;

				var gid:Int;
				if (rangeOffset == 0) {
					gid = (cp + delta) & 0xFFFF;
				} else {
					var p = idRangeOffsetBase + seg * 2 + rangeOffset + (cp - start) * 2;
					gid = readU16At(bytes, p);
					if (gid != 0)
						gid = (gid + delta) & 0xFFFF;
				}

				if (gid != 0)
					cmap.set(cp, gid);
			}
		}
	}

	private function parseCmapFormat12(input:BytesInput):Void {
		input.readUInt16(); // format
		input.readUInt16(); // reserved
		input.readInt32(); // length
		input.readInt32(); // language
		var numGroups = input.readInt32();

		for (i in 0...numGroups) {
			var startChar = input.readInt32();
			var endChar = input.readInt32();
			var startGlyph = input.readInt32();
			for (cp in startChar...(endChar + 1)) {
				cmap.set(cp, startGlyph + (cp - startChar));
			}
		}
	}

	// ------------------------------------------------------------------
	// kern
	// ------------------------------------------------------------------

	private function parseKern(bytes:Bytes):Void {
		kerning = new Map();

		var info = font._tableOffsets.get("kern");
		if (info == null)
			return;

		var input = new BytesInput(bytes);
		input.bigEndian = true;
		input.position = info.offset;

		input.readUInt16(); // version
		var nTables = input.readUInt16();

		for (t in 0...nTables) {
			var startTable = input.position;
			input.readUInt16(); // subtable version
			var length = input.readUInt16();
			var coverage = input.readUInt16();

			var format = coverage >> 8;
			var horizontal = (coverage & 0x01) != 0;
			var minimum = (coverage & 0x02) != 0;
			var crossStream = (coverage & 0x04) != 0;

			if (format == 0 && horizontal && !minimum && !crossStream) {
				var nPairs = input.readUInt16();
				input.readUInt16(); // searchRange
				input.readUInt16(); // entrySelector
				input.readUInt16(); // rangeShift

				for (p in 0...nPairs) {
					var left = input.readUInt16();
					var right = input.readUInt16();
					var value = input.readInt16();
					var row = kerning.get(left);
					if (row == null) {
						row = new Map();
						kerning.set(left, row);
					}
					row.set(right, value);
				}
			}

			input.position = startTable + length;
		}
	}

	// ------------------------------------------------------------------
	// loca + glyf
	// ------------------------------------------------------------------

	private function parseLoca(bytes:Bytes):Void {
		loca = [];

		var info = font._tableOffsets.get("loca");
		var glyfInfo = font._tableOffsets.get("glyf");
		if (info == null || glyfInfo == null)
			return;

		var input = new BytesInput(bytes);
		input.bigEndian = true;
		input.position = info.offset;

		if (indexToLocFormat == 0) {
			for (i in 0...numGlyphs + 1) {
				loca.push(input.readUInt16() * 2);
			}
		} else {
			for (i in 0...numGlyphs + 1) {
				loca.push(input.readInt32());
			}
		}

		glyfOffset = glyfInfo.offset;
		glyfLength = glyfInfo.length;
	}

	private function parseCFF(bytes:Bytes):Void {
		var info = font._tableOffsets.get("CFF ");
		if (info == null)
			return;
		isCFF = true;
		cff = new CFF(bytes, info.offset);
	}

	// ------------------------------------------------------------------
	// Public API
	// ------------------------------------------------------------------

	public function glyphIndexFor(codepoint:Int):Int {
		var g = cmap.get(codepoint);
		return g == null ? 0 : g;
	}

	public function getGlyph(index:Int):Glyph {
		if (index < 0 || index >= numGlyphs)
			return null;
		var cached = glyphCache.get(index);
		if (cached != null)
			return cached;
		var glyph = Glyph.parse(this, index);
		glyphCache.set(index, glyph);
		return glyph;
	}

	public function getGlyphFor(codepoint:Int):Glyph {
		return getGlyph(glyphIndexFor(codepoint));
	}

	public function getKerning(left:Int, right:Int):Int {
		var row = kerning.get(left);
		if (row == null)
			return 0;
		var v = row.get(right);
		return v == null ? 0 : v;
	}

	public static inline function readU16At(bytes:Bytes, offset:Int):Int {
		return (bytes.get(offset) << 8) | bytes.get(offset + 1);
	}
}
