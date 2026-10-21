package test;

import openfl.Lib;
import openfl.display.Sprite;
import openfl.events.KeyboardEvent;
import openfl.ui.Keyboard;
import xfl.XFLParser;
import xfl.factory.OpenFlFactory;
import haxe.io.Path;

class TestText extends Sprite {
	function new() {
		super();
		var xfl_path = "C:/Projects/xfl-parser/fla/text/text.xfl";
		var document = new XFLParser().parse(xfl_path, {excludeHiddenLayers: true});
		var factory = new OpenFlFactory(document, {adjustFrameRate: true});
		var mc = factory.createMovieClip("Scene 1");
		addChild(mc);
		mc.scaleX = mc.scaleY = 2;
	}
}
