package xfl.parser;

import haxe.Json;
import haxe.ds.StringMap;
import haxe.io.BytesInput;
import haxe.zip.Entry;
import haxe.zip.Reader;
import xfl.core.Document;

using Lambda;

#if sys
import sys.io.File;
#end

@:access(xfl.core.Document)
class ZipParser {
	public function new() {}

	public function parse(filePath:String):Document {
		#if sys
		var bytes = File.getBytes(filePath);
		var entries = Reader.readZip(new BytesInput(bytes));
		var str:String = null;
		var map = new StringMap<Entry>();
		for (e in entries) {
			map.set(e.fileName, e);
		}
		var documentEntry = map.get("document.json");
		if (documentEntry == null) {
			throw "document.json not found in zip file";
		} else {
			str = Reader.unzip(documentEntry).toString();
		}
		var jsonParser = new JSONParser();
		var document = jsonParser.parseString(str);
		document._zipEntryMap = map;
		document.path = filePath;
		return document;
		#else
		throw "File system not supported.";
		#end
	}
}
