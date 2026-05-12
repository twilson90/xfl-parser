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

		// var document = Document.fromFile("C:/Projects/xfl-parser/fla/test3.fla/test3.xfl");
		var document = Document.fromFile("C:/Projects/xfl-parser/fla/test2.fla/test2.xfl");
		// document.exportZip("C:/Projects/xfl-parser/out/test2.zip");
		// var document2 = Document.fromFile("C:/Projects/xfl-parser/out/test2.zip");
		// var document = parser.parseZip("C:/Projects/xfl-parser/out/test2.zip");
		var factory = new OpenFlFactory(document, {adjustFrameRate: true});
		var mc = factory.createScene();
		mc.stopAllMovieClips();
		addChild(mc);

		var p:MovieClip = null;
		var dir:MovieClip = null;
		var action:MovieClip = null;

		function goto(mc:MovieClip, frame:Int) {
			if (mc == null)
				return;
			var isPlaying = mc.isPlaying;
			mc.gotoAndStop(((frame - 1 + mc.totalFrames) % mc.totalFrames) + 1);
			mc.stopAllMovieClips();
			if (isPlaying)
				mc.play();
		}

		function moveFrame(mc:MovieClip, delta:Int) {
			if (mc == null)
				return;
			goto(mc, mc.currentFrame + delta);
		}

		function nextFrame(mc:MovieClip) {
			moveFrame(mc, 1);
		}

		function prevFrame(mc:MovieClip) {
			moveFrame(mc, -1);
		}

		function update() {
			p = cast mc.getChildByName("p");
			dir = (p != null) ? cast p.getChildAt(0) : null;
			action = (dir != null) ? cast dir.getChildAt(0) : null;
		}

		function onKeyDown(e:KeyboardEvent) {
			switch (e.keyCode) {
				case Keyboard.SPACE:
					if (action.isPlaying)
						action.stop();
					else
						action.play();
				case Keyboard.R:
					// reverse = !reverse;
				case Keyboard.A:
					nextFrame(p);
					update();
					if (p != null)
						trace(p.currentFrameLabel);
				case Keyboard.S:
					nextFrame(dir);
					update();
					if (dir != null)
						trace(dir.currentFrameLabel);
				case Keyboard.PERIOD:
					nextFrame(action);
					update();
				case Keyboard.COMMA:
					prevFrame(action);
					update();
				case Keyboard.NUMBER_0:
					goto(p, 1);
					update();
					goto(action, 1);
					update();
			}
		}

		function onExitFrame(e:Event) {
			for (c in action.__children)
				c.__stopAllMovieClips();
		}

		function onEnterFrame(e:Event) {}

		// function walk(o:DisplayObjectContainer, space = "") {
		// 	if (o == null)
		// 		return;
		// 	for (i in 0...o.numChildren) {
		// 		var dc = o.getChildAt(i);
		// 		trace(space + dc);
		// 		if (Std.isOfType(dc, DisplayObjectContainer))
		// 			walk(cast dc, space + " ");
		// 	}
		// }

		// walk(mc);

		update();
		Lib.current.stage.addEventListener(KeyboardEvent.KEY_DOWN, onKeyDown);
		Lib.current.stage.addEventListener(Event.ENTER_FRAME, onEnterFrame);
		Lib.current.stage.addEventListener(Event.EXIT_FRAME, onExitFrame);
	}
}
