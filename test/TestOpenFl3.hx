package test;

import sys.io.File;
import openfl.display.Sprite;
import xfl.XFLParser;
import xfl.factory.OpenFlFactory;
import xfl.factory.OpenFlBundle;
import serializer.Serializer;
import haxe.io.Path;

class TestOpenFl3 extends Sprite {
	var mc:MovieClip2;

	function new() {
		super();
		var dir = "C:/Projects/xfl-parser";
		var xfl_path = Path.join([dir, "fla/test3/test3.xfl"]);
		var parser = new XFLParser();
		var doc = parser.parse(xfl_path);
		var bundle = new OpenFlBundle(doc);
		var bytes = bundle.serialize();
	}
}
