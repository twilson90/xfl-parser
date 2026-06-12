package;

import openfl.display.Sprite;
import xfl.core.Document;
import xfl.factory.OpenFlFactory;
import openfl.events.KeyboardEvent;
import openfl.ui.Keyboard;
import openfl.Lib;

@:access(openfl.display.MovieClip)
class TestOpenFl2 extends Sprite {
	function new() {
		super();

		var document = Document.fromFile("C:/Projects/xfl-parser/fla/test3/test3.xfl");
		var factory = new OpenFlFactory(document);
		var mc = factory.createMovieClip("bench");
		addChild(mc);
		mc.stopAllMovieClips();
		// function onKeyDown(e:KeyboardEvent) {
		// 	switch (e.keyCode) {
		// 		case Keyboard.PERIOD:
		// 			mc.stop();
		// 			mc.nextFrame();
		// 		case Keyboard.COMMA:
		// 			mc.stop();
		// 			mc.prevFrame();
		// 		case Keyboard.SPACE:
		// 			if (mc.isPlaying)
		// 				mc.stop();
		// 			else
		// 				mc.play();
		// 	}
		// }
		// Lib.current.stage.addEventListener(KeyboardEvent.KEY_DOWN, onKeyDown);
	}
}
