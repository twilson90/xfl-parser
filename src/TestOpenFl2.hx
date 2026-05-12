package;

import openfl.display.DisplayObjectContainer;
import openfl.display.MovieClip;
import xfl.core.Document;
import xfl.parser.JSONParser;
import openfl.Lib;
import openfl.display.DisplayObject;
import openfl.display.Sprite;
import openfl.events.KeyboardEvent;
import openfl.events.MouseEvent;
import openfl.events.Event;
import openfl.ui.Keyboard;
import xfl.parser.XFLParser;
import xfl.factory.OpenFlFactory;

class TestOpenFl extends Sprite {
	function new() {
		super();

		var document = Document.fromFile("C:/Projects/xfl-parser/fla/test3.fla/test3.xfl");
		var factory = new OpenFlFactory(document, {adjustFrameRate: true});
		var mc = factory.createScene();
		addChild(mc);

		function onExitFrame(e:Event) {
			trace(mc.currentFrame, mc.__children);
			for (c in mc.__children) {
				c.__stopAllMovieClips();
			}
		}
		Lib.current.stage.addEventListener(Event.EXIT_FRAME, onExitFrame);
	}
}
