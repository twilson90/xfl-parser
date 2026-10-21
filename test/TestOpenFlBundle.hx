package test;

import openfl.display.BitmapData;
import openfl.Lib;
import openfl.display.Sprite;
import openfl.text.TextField;
import openfl.text.TextFormat;
import openfl.events.Event;
import openfl.events.KeyboardEvent;
import openfl.ui.Keyboard;
import xfl.XFLParser;
import xfl.XFLDocument;
import xfl.factory.OpenFlFactory;
import haxe.io.Path;

class TestOpenFlBundle extends Sprite {
	var mc:MovieClip2;

	function new() {
		super();

		var dir = "C:/Projects/xfl-parser";
		var xfl_path = Path.join([dir, "fla/test3/test3.xfl"]);
		var parser = new XFLParser();
		var document = parser.parse(xfl_path, {dummyBitmaps: true});
		var factory = new OpenFlFactory(document, {adjustFrameRate: true});
		factory.cacheShapes({lods: [1]});
		var bytes = factory.bake({compression: 9});
		// var resolveBitmap = (bitmap:XFLBitmap) -> {
		// 	var bd = new BitmapData(bitmap.width, bitmap.height, true);
		// 	bd.noise(123);
		// 	return bd;
		// };
		var factory2 = OpenFlFactory.fromBytes(bytes, {}); //
		mc = factory2.createMovieClip("Scene 1");
		addChild(mc);

		// init2();
	}

	function init2() {
		var c:MovieClip2 = cast mc.getChildAt(0);
		c.stopAllMovieClips();
		var tf = new TextField();
		tf.defaultTextFormat = new TextFormat("Arial", 16, 0x000000);
		tf.text = "";
		addChild(tf);
		var lastPercent:Float = 0;
		function onEnterFrame(e:Event) {
			var percent = Lib.current.mouseX / Lib.current.stage.stageWidth;
			if (lastPercent != percent) {
				var f = 1 + percent * c.totalFrames;
				tf.text = toFixed(f, 2);
				c.gotoAndStop(f);
			}
			lastPercent = percent;
		}
		Lib.current.stage.addEventListener(Event.ENTER_FRAME, onEnterFrame);
	}

	function init() {
		mc.stopAllMovieClips();
		mc.play();

		// var g = cast(mc.getChildAt(0), Sprite).graphics.readGraphicsData(true);
		// var s = new Shape();
		// s.graphics.drawGraphicsData(g);
		// addChild(s);
		// s.x = 100;
		// s.y = 100;
		// trace(g);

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
			if (action == null)
				return;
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
			if (action != null)
				action.playbackSpeed = 5;
		}

		update();

		Lib.current.stage.addEventListener(KeyboardEvent.KEY_DOWN, onKeyDown);
		Lib.current.stage.addEventListener(Event.ENTER_FRAME, onEnterFrame);
		Lib.current.stage.addEventListener(Event.EXIT_FRAME, onExitFrame);
	}

	public static function toFixed(value:Float, decimals:Int):String {
		var factor = Math.pow(10, decimals);
		var rounded = Math.round(value * factor) / factor;

		var s = Std.string(rounded);

		if (decimals == 0)
			return s;

		var dot = s.indexOf(".");
		if (dot == -1) {
			s += ".";
			dot = s.length - 1;
		}

		var digits = s.length - dot - 1;

		while (digits < decimals) {
			s += "0";
			digits++;
		}

		return s;
	}
}
