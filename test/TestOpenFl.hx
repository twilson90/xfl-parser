package test;

import openfl.Lib;
import openfl.display.Sprite;
import openfl.events.KeyboardEvent;
import openfl.ui.Keyboard;
import xfl.XFLParser;
import xfl.factory.OpenFlFactory;
import haxe.io.Path;

class TestOpenFl extends Sprite {
	var mc:MovieClip2;

	function new() {
		super();
		var t0 = haxe.Timer.stamp();
		// var xfl_path = "C:/Projects/xfl-parser/fla/test2/test2.xfl";
		var xfl_path = "C:\\Users\\hedge\\Downloads\\testxfl\\Untitled-1\\Untitled-1.xfl";
		var parser = new XFLParser();
		var document = parser.parse(xfl_path);
		var factory = new OpenFlFactory(document, {adjustFrameRate: true});
		mc = factory.createMovieClip("Scene 1");
		var t1 = haxe.Timer.stamp();
		trace('parsing time: ${t1 - t0}');
		addChild(mc);
		mc.stopAllMovieClips();
		// mc = cast mc.getChildAt(0);
		// Lib.current.stage.addEventListener(KeyboardEvent.KEY_DOWN, onKeyDown);
	}

	function onKeyDown(e:KeyboardEvent) {
		switch (e.keyCode) {
			case Keyboard.SPACE:
				if (mc.isPlaying)
					mc.stop();
				else
					mc.play();
			case Keyboard.PERIOD:
				mc.nextFrame();
				trace(mc.currentFrameFloat);
			case Keyboard.COMMA:
				mc.prevFrame();
				trace(mc.currentFrameFloat);
		}
	}
}
