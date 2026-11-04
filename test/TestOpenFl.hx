package test;

import openfl.Lib;
import openfl.display.Sprite;
import openfl.events.Event;
import openfl.events.MouseEvent;
import xfl.XFLParser;
import xfl.factory.OpenFlFactory;

class TestOpenFl extends Sprite {
	var mc:MovieClip2;

	// @:keep
	// static var _shaderRegistry = [test.TestShader];
	// --- pan state ---
	var _dragging = false;
	var _dragStartX = 0.0;
	var _dragStartY = 0.0;
	var _mcStartX = 0.0;
	var _mcStartY = 0.0;

	// --- zoom state ---
	var _zoom = 1.0;

	static inline var MIN_ZOOM = 0.1;
	static inline var MAX_ZOOM = 100.0;
	static inline var ZOOM_STEP = 1.1; // per wheel notch

	function new() {
		super();

		var t0 = haxe.Timer.stamp();
		var xfl_path = "C:\\Users\\hedge\\Downloads\\testxfl\\Untitled-1\\Untitled-1.xfl";
		var parser = new XFLParser();
		var document = parser.parse(xfl_path);
		var factory = new OpenFlFactory(document, {adjustFrameRate: true});
		mc = factory.createMovieClip("Scene 1");
		var t1 = haxe.Timer.stamp();
		trace('parsing time: ${t1 - t0}');

		addChild(mc);
		mc.stopAllMovieClips();

		_zoom = mc.scaleX;
		installControls();
	}

	// ------------------------------------------------------------------------

	function installControls() {
		var stage = Lib.current.stage;
		stage.addEventListener(MouseEvent.MOUSE_WHEEL, onWheel);
		stage.addEventListener(MouseEvent.MOUSE_DOWN, onMouseDown);
		stage.addEventListener(MouseEvent.MOUSE_UP, onMouseUp);
		stage.addEventListener(MouseEvent.MOUSE_MOVE, onMouseMove);
		// If the user releases outside the window, MOUSE_UP never fires —
		// reset drag state so the next drag doesn't teleport the mc.
		stage.addEventListener(Event.MOUSE_LEAVE, onMouseUp);
	}

	// ---- zoom around cursor ----

	function onWheel(e:MouseEvent) {
		// e.delta: one notch up is typically +1 (zoom in), down is -1.
		// Use pow so multi-notch scrolls scale geometrically.
		var factor = Math.pow(ZOOM_STEP, e.delta);
		var newZoom = clamp(_zoom * factor, MIN_ZOOM, MAX_ZOOM);
		if (newZoom == _zoom)
			return;

		// Local point of mc currently under the cursor. Anchor for the zoom:
		//   stage = mc.pos + local * zoom    =>    local = (stage - mc.pos) / zoom
		var sx = e.stageX;
		var sy = e.stageY;
		var lx = (sx - mc.x) / _zoom;
		var ly = (sy - mc.y) / _zoom;

		_zoom = newZoom;
		mc.scaleX = _zoom;
		mc.scaleY = _zoom;

		// Re-solve stage = mc.pos + local * zoom for mc.pos, so (lx, ly)
		// stays exactly under the cursor after the zoom.
		mc.x = sx - lx * _zoom;
		mc.y = sy - ly * _zoom;
	}

	// ---- drag to pan ----

	function onMouseDown(e:MouseEvent) {
		_dragging = true;
		_dragStartX = e.stageX;
		_dragStartY = e.stageY;
		_mcStartX = mc.x;
		_mcStartY = mc.y;
	}

	function onMouseUp(e:Dynamic) {
		_dragging = false;
	}

	function onMouseMove(e:MouseEvent) {
		if (!_dragging)
			return;
		mc.x = _mcStartX + (e.stageX - _dragStartX);
		mc.y = _mcStartY + (e.stageY - _dragStartY);
	}

	// ------------------------------------------------------------------------

	static inline function clamp(v:Float, lo:Float, hi:Float):Float {
		return v < lo ? lo : (v > hi ? hi : v);
	}
}
