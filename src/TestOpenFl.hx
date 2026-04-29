package;

import openfl.events.KeyboardEvent;
import xfl.XFLDocument;
import xfl.factory.OpenFlFactory;
import openfl.display.Sprite;
import openfl.display.DisplayObject;
import openfl.events.MouseEvent;
import openfl.events.Event;
import openfl.Lib;
import openfl.ui.Keyboard;

class TestOpenFl extends Sprite {
	function new() {
		super();
		var document = new XFLDocument("C:/Projects/xfl-parser/fla/test.fla/test.xfl");
		document.parse();

		var factory = new OpenFlFactory(document);
		var mc = factory.createTimeline(1);
		mc.stop();
		addChild(mc);

		function onClick(e:MouseEvent) {
			var displayObject:DisplayObject = cast e.target;
			trace(displayObject.transform.colorTransform.toString());
		}

		function onKeyDown(e:KeyboardEvent) {
			if (e.keyCode == Keyboard.SPACE) {
				if (mc.isPlaying)
					mc.stop();
				else
					mc.play();
			} else if (e.keyCode == Keyboard.PERIOD) {
				mc.nextFrame();
			} else if (e.keyCode == Keyboard.COMMA) {
				mc.prevFrame();
			}
		}
		Lib.current.stage.addEventListener(MouseEvent.CLICK, onClick);
		Lib.current.stage.addEventListener(KeyboardEvent.KEY_DOWN, onKeyDown);
	}
}
