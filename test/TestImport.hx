package test;

import xfl.XFLDocument;
import xfl.XFLParser;
import serializer.Serializer;
import sys.io.File;

class TestImport {
	static function main() {
		var parser = new XFLParser();
		var t0 = haxe.Timer.stamp();
		trace("parsing...");
		var doc = parser.parse("C:\\Projects\\WYP1\\fla\\rooms\\rooms.xfl");
		var t1 = haxe.Timer.stamp();
		trace("parse: " + (t1 - t0) + "s");
		var bytes = Serializer.serialize(doc);
		File.saveBytes("rooms.bin", bytes);
		var t2 = haxe.Timer.stamp();
		trace("serialize: " + (t2 - t1) + "s");
		var dom = Serializer.deserialize(bytes);
		var t3 = haxe.Timer.stamp();
		trace("deserialize: " + (t3 - t2) + "s");
		trace("bytes: " + (bytes.length));
	}
}
