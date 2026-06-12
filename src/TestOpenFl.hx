package;

import openfl.Lib;
import openfl.display.Sprite;
import openfl.events.Event;
import openfl.events.KeyboardEvent;
import openfl.ui.Keyboard;
import xfl.core.Document;
import xfl.factory.OpenFlFactory.MovieClip2;
import xfl.factory.OpenFlFactory;
import haxe.io.Path;
import sys.FileSystem;

class TestOpenFl extends Sprite {
	function new() {
		super();

		var dir = "C:/Projects/xfl-parser";
		var xfl_path = Path.join([dir, "fla/test2/test2.xfl"]);
		var zip_path = Path.join([dir, "out/test2.zip"]);
		if (!FileSystem.exists(zip_path)) {
			var document = Document.fromFile(xfl_path);
			new OpenFlFactory(document).bundle();
			document.exportZip(zip_path);
		}
		var document = Document.fromFile(zip_path);
		var factory = new OpenFlFactory(document, {adjustFrameRate: true});
		var mc = factory.createScene();
		mc.stopAllMovieClips();
		addChild(mc);

		var init = false;
		var update:Void->Void = null;
		var p:MovieClip2 = null;
		var dir:MovieClip2 = null;
		var action:MovieClip2 = null;

		function goto(mc:MovieClip2, frame:Int) {
			if (mc == null)
				return;
			var isPlaying = mc.isPlaying;
			mc.gotoAndStop(((frame - 1 + mc.totalFrames) % mc.totalFrames) + 1);
			mc.stopAllMovieClips();
			if (isPlaying)
				mc.play();
			update();
		}

		function moveFrame(mc:MovieClip2, delta:Int) {
			if (mc == null)
				return;
			goto(mc, mc.currentFrame + delta);
		}

		function nextFrame(mc:MovieClip2) {
			moveFrame(mc, 1);
		}

		function prevFrame(mc:MovieClip2) {
			moveFrame(mc, -1);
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
				case Keyboard.S:
					nextFrame(dir);
				case Keyboard.PERIOD:
					nextFrame(action);
				case Keyboard.COMMA:
					prevFrame(action);
				case Keyboard.NUMBER_0:
					goto(p, 1);
					goto(action, 1);
			}
		}

		function onExitFrame(e:Event) {
			for (c in action.__children)
				c.__stopAllMovieClips();
		}

		function onEnterFrame(e:Event) {}

		update = function() {
			p = cast mc.getChildByName("p");
			dir = (p != null) ? cast p.getChildAt(0) : null;
			action = (dir != null) ? cast dir.getChildAt(0) : null;
			if (!init) {
				init = true;
				goto(p, 1);
				goto(dir, 7); // photos
			}
			// if (action != null)
			// 	action.playbackSpeed = 0.25;
		}

		update();

		Lib.current.stage.addEventListener(KeyboardEvent.KEY_DOWN, onKeyDown);
		Lib.current.stage.addEventListener(Event.ENTER_FRAME, onEnterFrame);
		Lib.current.stage.addEventListener(Event.EXIT_FRAME, onExitFrame);
	}
}
