package xfl.text;

import haxe.io.Bytes;
import haxe.io.BytesInput;
import haxe.io.Path;
#if sys
import sys.io.File;
import sys.FileSystem;
#end

class Font {
	public static var fontPathCacheFile:String = null;

	// Instance cache: font name (lowercased) or file path -> Font
	private static var cache:Map<String, Font> = new Map();

	// User-registered font directories. Scanned *before* the system
	// directories, so any font found here shadows a system font with the
	// same name. Order = priority (first added wins).
	private static var customFontDirectories:Array<String> = [];

	// Combined name (lowercased) -> absolute font file path map. Built
	// lazily on first lookup and invalidated whenever custom directories
	// change. null means "not built yet".
	private static var fontPathCache:Map<String, String> = null;

	private var _tableOffsets:Map<String, TableOffset> = new Map();
	private var _bytes:Bytes;
	private var _data:FontData;

	public var path:String;
	public var fullName:String = "";
	public var postScriptName:String = "";
	public var familyName:String = "";
	public var styleName:String = "";

	public var bytes(get, never):Bytes;
	public var data(get, never):FontData;

	public function new(path:String, bytes:Bytes = null) {
		this.path = path;

		if (bytes == null && path != null && path != "") {
			#if sys
			bytes = File.getBytes(path);
			#end
		}

		if (bytes == null)
			throw "Font: no data for " + path;
		_bytes = bytes;

		parseDirectory();
		parseName();

		if (fullName != "")
			cache.set(fullName.toLowerCase(), this);
		if (postScriptName != "")
			cache.set(postScriptName.toLowerCase(), this);
		if (path != null && path != "")
			cache.set(path, this);
	}

	public static function fromPath(path:String):Font {
		return new Font(path);
	}

	public static function fromBytes(bytes:Bytes):Font {
		return new Font(null, bytes);
	}

	// ------------------------------------------------------------------
	// Custom font directories (public API)
	// ------------------------------------------------------------------

	/**
	 * Registers a directory scanned before the system directories. Fonts
	 * found here take priority over system fonts with the same name.
	 * Directories are searched in registration order.
	 */
	public static function addFontDirectory(dir:String):Void {
		if (dir == null || dir == "")
			return;
		if (customFontDirectories.indexOf(dir) >= 0)
			return;
		customFontDirectories.push(dir);
		invalidateFontPathCache();
	}

	/** Registers several directories at once (see `addFontDirectory`). */
	public static function addFontDirectories(dirs:Array<String>):Void {
		if (dirs == null)
			return;
		var added = false;
		for (d in dirs) {
			if (d == null || d == "")
				continue;
			if (customFontDirectories.indexOf(d) >= 0)
				continue;
			customFontDirectories.push(d);
			added = true;
		}
		if (added)
			invalidateFontPathCache();
	}

	/** Unregisters a previously added directory. */
	public static function removeFontDirectory(dir:String):Void {
		if (dir == null)
			return;
		var i = customFontDirectories.indexOf(dir);
		if (i < 0)
			return;
		customFontDirectories.splice(i, 1);
		invalidateFontPathCache();
	}

	/** Removes every user-registered directory. */
	public static function clearFontDirectories():Void {
		if (customFontDirectories.length == 0)
			return;
		customFontDirectories = [];
		invalidateFontPathCache();
	}

	/** The user-registered directories, in scan (priority) order. */
	public static function getCustomFontDirectories():Array<String> {
		return customFontDirectories.copy();
	}

	/**
	 * Forces the next lookup to rebuild the name -> path map. Call this
	 * if the contents of a registered directory changed at runtime.
	 */
	public static function rescanFontDirectories():Void {
		invalidateFontPathCache();
	}

	/**
	 * Note: this drops every cached `Font` instance, including ones
	 * created via `fromBytes`. Keep a reference if you still need them.
	 */
	private static function invalidateFontPathCache():Void {
		fontPathCache = null;
		cache = new Map();
	}

	// ------------------------------------------------------------------
	// Lookup
	// ------------------------------------------------------------------

	public static function getFont(name:String):Font {
		if (name == null)
			return null;
		var key = name.toLowerCase();

		if (cache.exists(key))
			return cache.get(key);

		#if sys
		// An explicit file path always wins over name lookup.
		if (FileSystem.exists(name))
			return new Font(name);

		ensureFontPathCache();
		var path = fontPathCache.get(key);
		if (path != null) {
			if (FileSystem.exists(path)) {
				try {
					return new Font(path);
				} catch (e:Dynamic) {
					trace('Font: failed to load $path: $e');
					fontPathCache.remove(key);
				}
			} else {
				fontPathCache.remove(key);
			}
		}
		#end

		return cache.get(key);
	}

	public function get_bytes():Bytes {
		return _bytes;
	}

	public function get_data():FontData {
		if (_data == null)
			_data = new FontData(this);
		return _data;
	}

	// ------------------------------------------------------------------
	// Container parsing
	// ------------------------------------------------------------------

	private function parseDirectory():Void {
		var bytes = _bytes;
		var input = new BytesInput(bytes);

		input.bigEndian = true;

		// TTC check.
		var baseOffset = 0;
		if (bytes.length >= 4 && readTagAt(bytes, 0) == "ttcf") {
			input.position = 12;
			baseOffset = input.readInt32();
		}

		input.position = baseOffset;
		var sfntVersion = input.readInt32();
		if (sfntVersion != 0x00010000 && sfntVersion != 0x74727565 && sfntVersion != 0x4F54544F)
			throw "Font: unrecognized sfnt version 0x" + StringTools.hex(sfntVersion, 8);

		var numTables = input.readUInt16();
		input.readUInt16(); // searchRange
		input.readUInt16(); // entrySelector
		input.readUInt16(); // rangeShift

		_tableOffsets = new Map();
		for (i in 0...numTables) {
			var tag = readTag(input);
			input.readInt32(); // checksum
			var offset = input.readInt32();
			var length = input.readInt32();
			_tableOffsets.set(tag, {offset: offset, length: length});
		}
	}

	// ------------------------------------------------------------------
	// name table
	// ------------------------------------------------------------------

	private function parseName():Void {
		var info = _tableOffsets.get("name");
		if (info == null)
			return;

		var input = new BytesInput(_bytes);
		input.bigEndian = true;
		input.position = info.offset;

		input.readUInt16(); // format
		var count = input.readUInt16();
		var stringOffset = input.readUInt16();

		var bestScore = new Map<Int, Int>();
		var bestValue = new Map<Int, String>();

		for (i in 0...count) {
			var platformID = input.readUInt16();
			var encodingID = input.readUInt16();
			var languageID = input.readUInt16();
			var nameID = input.readUInt16();
			var length = input.readUInt16();
			var offset = input.readUInt16();

			// Score by platform/language preference.
			var score = 0;
			if (platformID == 3 && languageID == 0x0409)
				score = 100;
			else if (platformID == 3 && languageID == 0)
				score = 90;
			else if (platformID == 0)
				score = 80;
			else if (platformID == 1 && languageID == 0)
				score = 70;
			else
				continue;

			var prev = bestScore.get(nameID);
			if (prev != null && prev >= score)
				continue;

			var savePos = input.position;
			input.position = info.offset + stringOffset + offset;
			var nameBytes = input.read(length);
			input.position = savePos;

			var str:String = switch (platformID) {
				case 0, 3: decodeUTF16BE(nameBytes);
				case 1: decodeMacRoman(nameBytes);
				default: null;
			};

			if (str != null && str.length > 0) {
				bestScore.set(nameID, score);
				bestValue.set(nameID, str);
			}
		}

		var v;
		v = bestValue.get(1);
		if (v != null)
			familyName = v;
		v = bestValue.get(2);
		if (v != null)
			styleName = v;
		v = bestValue.get(4);
		if (v != null)
			fullName = v;
		v = bestValue.get(6);
		if (v != null)
			postScriptName = v;
	}

	// ------------------------------------------------------------------
	// Font path cache (name -> path)
	//
	// One pass over a single ordered directory list:
	//   [ custom dirs..., system dirs... ]
	// First match wins, which is exactly the priority semantics we want.
	// ------------------------------------------------------------------

	private static function ensureFontPathCache():Void {
		#if sys
		if (fontPathCache != null)
			return;

		fontPathCache = new Map();

		// 1. Custom directories are scanned first and win over everything
		//    else. scanFontDirectory/addFontNames only add entries that
		//    aren't already present, so scan order == priority.
		for (dir in customFontDirectories)
			scanFontDirectory(dir, fontPathCache);

		// 2. Persistent cache (system fonts only) as a fast path.
		var loadedFromDisk = loadFontPathCache();

		// 3. If there was no persistent cache, scan the system dirs now.
		if (!loadedFromDisk) {
			for (dir in getSystemFontDirectories())
				scanFontDirectory(dir, fontPathCache);
			saveFontPathCache();
		}
		#end
	}

	private static function scanFontDirectory(dir:String, found:Map<String, String>):Void {
		#if sys
		if (!FileSystem.exists(dir))
			return;
		var entries:Array<String>;
		try {
			entries = FileSystem.readDirectory(dir);
		} catch (e:Dynamic) {
			return;
		}
		for (file in entries) {
			var p = Path.join([dir, file]);
			if (FileSystem.isDirectory(p)) {
				scanFontDirectory(p, found);
				continue;
			}
			if (!isFontFile(file))
				continue;
			try {
				var f = new Font(p);
				addFontNames(found, f, p);
			} catch (e:Dynamic) {
				trace('Font: failed to load $p: $e');
			}
		}
		#end
	}

	private static function addFontNames(map:Map<String, String>, f:Font, path:String):Void {
		if (f.fullName != "") {
			var k = f.fullName.toLowerCase();
			if (!map.exists(k))
				map.set(k, path);
		}
		if (f.postScriptName != "") {
			var k = f.postScriptName.toLowerCase();
			if (!map.exists(k))
				map.set(k, path);
		}
		if (f.familyName != "") {
			if (f.styleName != "") {
				var k = (f.familyName + " " + f.styleName).toLowerCase();
				if (!map.exists(k))
					map.set(k, path);
			}
			var k2 = f.familyName.toLowerCase();
			if (!map.exists(k2))
				map.set(k2, path);
		}
	}

	private static function isFontFile(name:String):Bool {
		var ext = Path.extension(name).toLowerCase();
		return ext == "ttf" || ext == "otf" || ext == "ttc" || ext == "otc";
	}

	// ------------------------------------------------------------------
	// System font directories
	// ------------------------------------------------------------------

	private static function getSystemFontDirectories():Array<String> {
		var dirs = [];
		#if sys
		switch (Sys.systemName()) {
			case "Windows":
				var w = Sys.getEnv("SystemRoot");
				if (w != null)
					dirs.push(Path.join([w, "Fonts"]));
				var l = Sys.getEnv("LOCALAPPDATA");
				if (l != null)
					dirs.push(Path.join([l, "Microsoft", "Windows", "Fonts"]));
			case "Mac":
				dirs.push("/System/Library/Fonts");
				dirs.push("/Library/Fonts");
				var h = Sys.getEnv("HOME");
				if (h != null)
					dirs.push(Path.join([h, "Library", "Fonts"]));
			case "Linux":
				dirs.push("/usr/share/fonts");
				dirs.push("/usr/local/share/fonts");
				var h = Sys.getEnv("HOME");
				if (h != null)
					dirs.push(Path.join([h, ".fonts"]));
		}
		#end
		return dirs;
	}

	// ------------------------------------------------------------------
	// Persistent font path cache (system fonts only)
	// ------------------------------------------------------------------

	private static function loadFontPathCache():Bool {
		#if sys
		var p = fontPathCacheFile;
		if (p == null || !FileSystem.exists(p))
			return false;
		try {
			var content = File.getContent(p);
			var any = false;
			for (line in content.split("\n")) {
				if (line == "")
					continue;
				var idx = line.indexOf("\t");
				if (idx <= 0)
					continue;
				var key = line.substr(0, idx);
				var val = line.substr(idx + 1);
				if (key.length > 0 && val.length > 0 && !fontPathCache.exists(key)) {
					fontPathCache.set(key, val);
					any = true;
				}
			}
			return any;
		} catch (e:Dynamic) {
			trace('Font: failed to read cache file $p: $e');
			return false;
		}
		#else
		return false;
		#end
	}

	private static function saveFontPathCache():Void {
		#if sys
		if (fontPathCache == null)
			return;
		var p = fontPathCacheFile;
		if (p == null)
			return;
		try {
			var systemDirs = getSystemFontDirectories();
			var sb = new StringBuf();
			for (k in fontPathCache.keys()) {
				var v = fontPathCache.get(k);
				if (v == null || v == "")
					continue;
				if (!FileSystem.exists(v))
					continue;
				// Only persist system font entries. Custom directory
				// entries would become stale if the directory is later
				// removed.
				if (!isUnderAnyDir(v, systemDirs))
					continue;
				// Sanitize key (tabs/newlines would corrupt the TSV).
				var kk = k.split("\t").join(" ").split("\n").join(" ").split("\r").join(" ");
				sb.add(kk);
				sb.add("\t");
				sb.add(v);
				sb.add("\n");
			}
			File.saveContent(p, sb.toString());
		} catch (e:Dynamic) {
			trace('Font: failed to write cache file $p: $e');
		}
		#end
	}

	private static function isUnderAnyDir(path:String, dirs:Array<String>):Bool {
		for (d in dirs) {
			if (d == null || d == "")
				continue;
			if (StringTools.startsWith(path, d))
				return true;
		}
		return false;
	}

	// ------------------------------------------------------------------
	// Decoding helpers
	// ------------------------------------------------------------------

	private static function decodeMacRoman(bytes:Bytes):String {
		var s = new StringBuf();
		for (i in 0...bytes.length)
			s.addChar(bytes.get(i));
		return s.toString();
	}

	public static function decodeUTF16BE(bytes:Bytes):String {
		var len = bytes.length;
		if ((len & 1) != 0)
			throw "Invalid UTF-16BE length";

		var out = new StringBuf();
		var i = 0;
		while (i < len) {
			var code = (bytes.get(i) << 8) | bytes.get(i + 1);
			i += 2;
			if (code >= 0xD800 && code <= 0xDBFF && i + 1 < len) {
				var lo = (bytes.get(i) << 8) | bytes.get(i + 1);
				if (lo >= 0xDC00 && lo <= 0xDFFF) {
					i += 2;
					code = 0x10000 + ((code - 0xD800) << 10) + (lo - 0xDC00);
				}
			}
			out.addChar(code);
		}
		return out.toString();
	}

	private static function readTag(input:BytesInput):String {
		return String.fromCharCode(input.readByte()) + String.fromCharCode(input.readByte()) + String.fromCharCode(input.readByte())
			+ String.fromCharCode(input.readByte());
	}

	private static function readTagAt(bytes:Bytes, offset:Int):String {
		return String.fromCharCode(bytes.get(offset)) + String.fromCharCode(bytes.get(offset + 1)) + String.fromCharCode(bytes.get(offset + 2))
			+ String.fromCharCode(bytes.get(offset + 3));
	}
}

typedef TableOffset = {offset:Int, length:Int}
