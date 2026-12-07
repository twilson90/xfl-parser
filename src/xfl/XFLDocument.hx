package xfl;

import haxe.ds.StringMap;
import xfl.Utils;
import serializer.ISerializable;
import haxe.io.Path;

using StringTools;

class XFLNode #if !macro implements ISerializable #end {
	@:noserialize public var document(default, null):XFLDocument;

	public function new() {}
}

class XFLDefinition extends XFLNode {
	public var id:Int;
	public var name:String;
	public var href:String;
}

@:access(xfl.XFLTimeline)
@:access(xfl.XFLLayer)
@:access(xfl.XFLFrame)
@:access(xfl.XFLElement)
class XFLDocument extends XFLNode {
	public var frameRate:Float;
	public var name:String;
	public var width:Int = 0;
	public var height:Int = 0;
	public var symbols:XFLCollection<XFLSymbol> = new XFLCollection();
	public var fonts:XFLCollection<XFLFont> = new XFLCollection();
	public var bitmaps:XFLCollection<XFLBitmap> = new XFLCollection();
	public var sounds:XFLCollection<XFLSound> = new XFLCollection();

	@:noserialize public var path:String;
	@:noserialize public var directory:String;
	@:noserialize public var binDataDirectory:String;
	@:noserialize public var libraryDirectory:String;
	@:noserialize public var guid:String;
	@:noserialize public var resolveBitmap:XFLBitmap->Dynamic;

	public function new(?path:String) {
		super();
		this.path = path;
		if (path != null) {
			name = Path.withoutExtension(Path.withoutDirectory(path));
			directory = Path.directory(path);
			binDataDirectory = Path.join([Path.directory(path), "bin"]);
			libraryDirectory = Path.join([Path.directory(path), "LIBRARY"]);
		}
	}

	public function getSymbolById(id:Int):XFLSymbol {
		return symbols.getById(id);
	};

	public function getBitmapById(id:Int):XFLBitmap {
		return bitmaps.getById(id);
	};

	public function getSoundById(id:Int):XFLSound {
		return sounds.getById(id);
	};

	public function getFontById(id:Int):XFLFont {
		return fonts.getById(id);
	};

	public function getSymbolByName(name:String):XFLSymbol {
		return symbols.getByName(name);
	};

	public function getBitmapByName(name:String):XFLBitmap {
		return bitmaps.getByName(name);
	};

	public function getSoundByName(name:String):XFLSound {
		return sounds.getByName(name);
	};

	public function getFontByName(name:String):XFLFont {
		return fonts.getByName(name);
	};

	public function getAllShapes():Array<XFLShape> {
		var result:Array<XFLShape> = [];
		for (symbol in symbols) {
			if (symbol.timeline != null) {
				for (layer in symbol.timeline.layers) {
					for (frame in layer.frames) {
						for (element in frame.elements) {
							if (element.type == SHAPE) {
								result.push(cast element);
							}
						}
					}
				}
			}
		}
		return result;
	}

	private function _finalize() {
		if (path == null) {
			path = "";
			directory = "";
			binDataDirectory = "";
			libraryDirectory = "";
			guid = "";
		}
		for (bitmap in bitmaps) {
			_finalizeBitmap(bitmap);
		}
		for (sound in sounds) {
			_finalizeSound(sound);
		}
		for (font in fonts) {
			_finalizeFont(font);
		}
		for (symbol in symbols) {
			_finalizeSymbol(symbol);
		}
	}

	private function _finalizeFont(font:XFLFont):Void {
		font.document = this;
	}

	private function _finalizeBitmap(bitmap:XFLBitmap):Void {
		bitmap.document = this;
	}

	private function _finalizeSound(sound:XFLSound):Void {
		sound.document = this;
	}

	private function _finalizeSymbol(symbol:XFLSymbol):Void {
		symbol.document = this;
		if (symbol.timeline == null)
			return;
		symbol.timeline._symbol = symbol;
		symbol.timeline.document = this;
		for (layer in symbol.timeline.layers) {
			layer.document = this;
			layer._timeline = symbol.timeline;
			layer._fixFrames();
			for (frame in layer.frames) {
				frame.document = this;
				frame._layer = layer;
				for (element in frame.elements) {
					element.document = this;
					element._frame = frame;
				}
			}
		}
	}
}

class XFLCollection<T:XFLDefinition> {
	public var length(get, never):Int;

	private var _length:Int = 0;
	private var _map:Map<Int, T> = new Map();
	private var _names:Map<String, Int> = new Map();

	public function new() {}

	function get_length():Int {
		return _length;
	}

	public function add(x:T):Void {
		if (_map.exists(x.id))
			throw "Duplicate item id: " + x.id;
		if (_names.exists(x.name))
			throw "Duplicate item name: " + x.name;
		_map.set(x.id, x);
		_names.set(x.name, x.id);
		_length++;
	}

	public function remove(x:T):Void {
		if (_map.remove(x.id)) {
			_names.remove(x.name);
			_length--;
		}
	}

	public function getById(id:Int):Null<T> {
		return _map.get(id);
	}

	public function getByName(name:String):Null<T> {
		var id = _names.get(name);
		return id != null ? _map.get(id) : null;
	}

	public function existsId(id:Int):Bool {
		return _map.exists(id);
	}

	public function existsName(name:String):Bool {
		return _names.exists(name);
	}

	public function iterator():Iterator<T> {
		return _map.iterator();
	}
}

class XFLSymbol extends XFLDefinition {
	public var isScene:Bool;
	public var timeline:XFLTimeline;
	public var scale9Grid:XFLRectangle;
	public var linkageClassName:String;
	public var linkageBaseClassName:String;
	public var isComponent:Bool;
}

class XFLFont extends XFLDefinition {}

class XFLMedia extends XFLDefinition {
	@:noserialize public var type(default, null):XFLMediaType;
	public var binDataHref:String = null;
}

class XFLSound extends XFLMedia {
	public var isMP3:Bool = false;
	public var sampleCount:Int = 0;
	public var sampleRate:Int = 0;
	public var channelCount:Int = 0;
	public var bitsPerSample:Int = 0;
	public var dataLength:Int = 0;

	public function new() {
		type = SOUND;
		super();
	}
}

class XFLBitmap extends XFLMedia {
	public var width:Int = 0;
	public var height:Int = 0;
	public var allowSmoothing:Bool = false;

	public function new() {
		type = BITMAP;
		super();
	}
}

// ELEMENTS

class XFLElement extends XFLNode {
	public var matrix:XFLMatrix = null;
	public var origin:XFLPoint = null;
	public var filters:Array<XFLFilter> = null;
	public var colorTransform:XFLColorTransform = null;
	public var bitmap:Dynamic = null; // used for exportAsBitmap + serialization
	public var alpha(get, set):Float;
	public var frame(get, never):XFLFrame;
	@:noserialize public var type(default, null):XFLElementType;

	@:noserialize private var _frame:XFLFrame;

	private inline function get_frame():XFLFrame {
		return _frame;
	}

	private inline function get_alpha():Float {
		return colorTransform?.alphaMultiplier ?? 1;
	}

	private inline function set_alpha(value:Float):Float {
		if (colorTransform == null)
			colorTransform = new XFLColorTransform();
		return colorTransform.alphaMultiplier = value;
	}
}

class XFLShape extends XFLElement {
	public var fillStyles:Array<XFLFillStyle> = [];
	public var strokeStyles:Array<XFLStrokeStyle> = [];
	public var edges:Array<XFLEdge> = [];
	public var isFloating:Bool = false;
	public var winding:XFLPathWinding = XFLPathWinding.EVEN_ODD;
	public var buffer:Dynamic = null; // used for serializing tesselated graphic data

	public var graph(get, never):XFLEdgeGraph;

	@:noserialize private var _graph:XFLEdgeGraph;

	public function new() {
		type = SHAPE;
		super();
	}

	private function get_graph() {
		if (_graph == null) {
			_graph = new XFLEdgeGraph();
			for (edge in edges)
				_graph.addEdgeLoop(edge);
		}
		return _graph;
	}

	public function copy() {
		var result = new XFLShape();
		result.matrix = matrix != null ? matrix.copy() : null;
		result.fillStyles = fillStyles.copy();
		result.strokeStyles = strokeStyles.copy();
		result.edges = edges.copy();
		result.isFloating = isFloating;
		result.winding = winding;
		return result;
	}
}

class XFLGroup extends XFLElement {
	public var elements:Array<XFLElement> = [];

	public function new() {
		type = GROUP;
		super();
	}
}

class XFLSymbolInstance extends XFLElement {
	public var name:String;
	public var symbolType:XFLSymbolType;
	public var symbolId:Int;
	public var firstFrame:Int;
	public var lastFrame:Int = -1;
	public var loop:XFLSymbolLoop = LOOP;
	public var visible:Bool = true;
	public var cacheAsBitmap:Bool;
	public var exportAsBitmap:Bool;
	public var blendMode:XFLBlendMode = NORMAL;
	public var opaqueBackground:String;
	public var metaData:Map<String, Dynamic>;

	public function new() {
		type = SYMBOL;
		super();
	}

	public function copy():XFLSymbolInstance {
		var result = new XFLSymbolInstance();
		result.matrix = matrix != null ? matrix.copy() : null;
		result.origin = origin != null ? origin.copy() : null;
		result.filters = filters != null ? filters.copy() : null;
		result.colorTransform = colorTransform != null ? colorTransform.copy() : null;
		result.name = name;
		result.symbolType = symbolType;
		result.symbolId = symbolId;
		result.firstFrame = firstFrame;
		result.lastFrame = lastFrame;
		result.loop = loop;
		result.visible = visible;
		result.cacheAsBitmap = cacheAsBitmap;
		result.exportAsBitmap = exportAsBitmap;
		result.blendMode = blendMode;
		result.opaqueBackground = opaqueBackground;
		result.metaData = metaData != null ? metaData.copy() : null;
		return result;
	}
}

class XFLBitmapInstance extends XFLElement {
	public var bitmapId:Int = -1;

	public function new() {
		type = BITMAP;
		super();
	}
}

class XFLTextField extends XFLElement {
	public var selectable:Bool = false;
	public var textFieldType:XFLTextFieldType = DYNAMIC;
	public var width:Float = 0.0;
	public var height:Float = 0.0;
	public var wrap:Bool = false;
	public var password:Bool = false;
	public var multiline:Bool = false;
	public var text:String = "";
	public var textFormats:Array<XFLTextFormat> = [];
	public var defaultTextFormat(get, never):Null<XFLTextFormat>;

	public function new() {
		type = TEXT_FIELD;
		super();
	}

	public inline function get_defaultTextFormat():XFLTextFormat {
		return textFormats[textFormats.length - 1];
	}
}

// EDGES / VERTICES

class XFLEdgeIterator {
	var input:String;
	var position:Int = 0;

	public function new(input:String) {
		this.input = input;
	}

	public function hasNext():Bool {
		return position < input.length;
	}

	private static function parseValue(buffer:String, values:Array<Float>) {
		// todo: work out what S<DIGIT> means and handle it properly
		if (buffer.length == 0)
			return;
		var value = Utils.parseXFLTwips1(buffer);
		Utils.assert(!Math.isNaN(value));
		values.push(value);
	}

	public function next():XFLSegment {
		skipUntilCommand();
		position++;

		var values:Array<Float> = [];
		var buffer = new StringBuf();
		var typeChar:Null<Int> = null;

		while (position < input.length && input.charCodeAt(position) != "!".code) {
			var char = input.charCodeAt(position);
			switch (char) {
				case " ".code, "\n".code, "\r".code, "\t".code:
					parseValue(buffer.toString(), values);
					buffer = new StringBuf();
				case "/".code, "|".code, "[".code:
					typeChar = char;
					parseValue(buffer.toString(), values);
					buffer = new StringBuf();
				default:
					buffer.addChar(char);
			}
			position++;
		}
		parseValue(buffer.toString(), values);

		var e:XFLSegment;
		switch (typeChar) {
			case "|".code, "/".code:
				return LINE(values[0], values[1], values[2], values[3]);
			case "[".code:
				return CURVE(values[0], values[1], values[2], values[3], values[4], values[5]);
			default:
				throw "Unknown path command type: " + typeChar;
		}
	}

	inline private function skipUntilCommand() {
		while (position < input.length && input.charAt(position) != "!") {
			position++;
		}
	}

	private static function isCommandChar(c:String):Bool {
		switch (c) {
			case "!", "|", "/", "[":
				return true;
			default:
				return false;
		}
	}
}

class XFLEdge {
	public var fillStyle0:Int = -1;
	public var fillStyle1:Int = -1;
	public var strokeStyle:Int = -1;
	public var segments:Array<XFLSegment> = [];

	public var hasFillStyle0(get, never):Bool;
	public var hasFillStyle1(get, never):Bool;
	public var hasStrokeStyle(get, never):Bool;
	public var centroid(get, never):XFLPoint;
	public var area(get, never):Float;
	public var perimeter(get, never):Float;
	public var bounds(get, never):XFLRectangle;

	@:noserialize private var _area:Null<Float>;
	@:noserialize private var _centroid:XFLPoint;
	@:noserialize private var _perimeter:Null<Float>;
	@:noserialize private var _bounds:XFLRectangle;

	public function new(fillStyle0:Int = -1, fillStyle1:Int = -1, strokeStyle:Int = -1, segments:Array<XFLSegment> = null) {
		this.fillStyle0 = fillStyle0;
		this.fillStyle1 = fillStyle1;
		this.strokeStyle = strokeStyle;
		this.segments = segments ?? [];
	}

	private function get_area() {
		if (_area == null)
			compute();
		return _area;
	}

	private function get_centroid() {
		if (_centroid == null)
			compute();
		return _centroid;
	}

	private function get_perimeter() {
		if (_perimeter == null)
			compute();
		return _perimeter;
	}

	private function get_bounds() {
		if (_bounds == null)
			compute();
		return _bounds;
	}

	function compute() {
		_area = 0;
		_perimeter = 0.0;
		var cx = 0.0;
		var cy = 0.0;
		_bounds = new XFLRectangle(Math.NaN, Math.NaN, Math.NaN, Math.NaN);
		for (e in segments) {
			switch (e) {
				case LINE(x0, y0, x1, y1):
					var cross = (x0 * y1 - x1 * y0);
					_area += cross;
					cx += (x0 + x1) * cross;
					cy += (y0 + y1) * cross;
					_perimeter += Utils.hypot(x1 - x0, y1 - y0);
					_bounds.expand(x0, y0);
					_bounds.expand(x1, y1);
				case CURVE(x0, y0, x1, y1, x2, y2):
					var sum = (x0 * y1 - x1 * y0 + x1 * y2 - x2 * y1 + x2 * y0 - x0 * y2);
					var cross = sum * 2 / 3;
					_area += cross;
					cx += (x0 + x1 + x2) * cross;
					cy += (y0 + y1 + y2) * cross;
					_perimeter += Utils.curveLength(x0, y0, x1, y1, x2, y2);
					Utils.curveBounds(x0, y0, x1, y1, x2, y2, _bounds);
			}
		}
		if (_area != 0) {
			var inv = 1 / (3 * _area);
			_centroid = new XFLPoint(cx * inv, cy * inv);
		} else {
			_centroid = new XFLPoint(0, 0);
		}
	}

	private function get_hasFillStyle0():Bool {
		return fillStyle0 != -1;
	}

	private function get_hasFillStyle1():Bool {
		return fillStyle1 != -1;
	}

	private function get_hasStrokeStyle():Bool {
		return strokeStyle != -1;
	}

	public function copy() {
		return new XFLEdge(fillStyle0, fillStyle1, strokeStyle, segments.copy());
	}

	public function flip() {
		var temp = fillStyle0;
		fillStyle0 = fillStyle1;
		fillStyle1 = temp;
	}

	public static function reverseSegments(segs:Array<XFLSegment>):Array<XFLSegment> {
		var out = [];
		var k = segs.length;
		while (k-- > 0)
			out.push(reverseSegment(segs[k]));
		return out;
	}

	public static function reverseSegment(seg:XFLSegment) {
		return switch (seg) {
			case LINE(x0, y0, x1, y1):
				LINE(x1, y1, x0, y0);
			case CURVE(x0, y0, x1, y1, x2, y2):
				CURVE(x2, y2, x1, y1, x0, y0);
		}
	}

	// 0 = identical
	public function similarity(other:XFLEdge):Float {
		var a = this;
		var b = other;
		var areaDiff = Math.abs(Math.abs(a.area) - Math.abs(b.area));
		var dx = a.centroid.x - b.centroid.x;
		var dy = a.centroid.y - b.centroid.y;
		var centroidDiff = Math.sqrt(dx * dx + dy * dy);
		var perimeterDiff = Math.abs(a.perimeter - b.perimeter);
		var score = (areaDiff * 0.01) + (centroidDiff * 1.0) + (perimeterDiff * 0.01);
		return score;
	}
}

class XFLVertex {
	public var x:Float;
	public var y:Float;
	public var edges:Array<XFLHEdge> = [];

	public function new(x:Float, y:Float) {
		this.x = x;
		this.y = y;
	}
}

class XFLHEdge {
	public var from:XFLVertex;
	public var to:XFLVertex;
	public var fillLeft:Int;
	public var fillRight:Int;
	public var segment:XFLSegment;

	public function new(from:XFLVertex, to:XFLVertex, fillLeft:Int, fillRight:Int, segment:XFLSegment) {
		this.from = from;
		this.to = to;
		this.fillLeft = fillLeft;
		this.fillRight = fillRight;
		this.segment = segment;
	}
}

class XFLEdgeGraph {
	var vertices:Map<String, XFLVertex> = new Map();
	var fillContours:Map<Int, Array<XFLFillContour>> = new Map();

	public var edges:Array<XFLHEdge> = [];

	public function new() {}

	function getVertex(x:Float, y:Float):XFLVertex {
		var k = x + "_" + y;
		var v = vertices.get(k);
		if (v == null) {
			v = new XFLVertex(x, y);
			vertices.set(k, v);
		}
		return v;
	}

	public function addEdge(x0:Float, y0:Float, x1:Float, y1:Float, fill0:Int, fill1:Int, edge:XFLSegment) {
		var a = getVertex(x0, y0);
		var b = getVertex(x1, y1);
		var e = new XFLHEdge(a, b, fill0, fill1, edge);
		a.edges.push(e);
		b.edges.push(e);
		edges.push(e);
	}

	public function addEdgeLoop(edge:XFLEdge) {
		for (segment in edge.segments) {
			switch (segment) {
				case LINE(x0, y0, x1, y1):
					addEdge(x0, y0, x1, y1, edge.fillStyle0, edge.fillStyle1, segment);
				case CURVE(x0, y0, x1, y1, x2, y2):
					addEdge(x0, y0, x2, y2, edge.fillStyle0, edge.fillStyle1, segment);
			}
		}
	}

	static inline function angle(ax:Float, ay:Float, bx:Float, by:Float):Float {
		return Math.atan2(by - ay, bx - ax);
	}

	function getNext(current:XFLActiveEdge, outEdges:Map<XFLVertex, Array<XFLActiveEdge>>):XFLActiveEdge {
		var v = current.end;
		var list = outEdges.get(v);
		if (list == null || list.length == 0)
			return null;

		// incoming direction (from current.end back to current.start)
		var inAngle = current.angle + Math.PI;
		inAngle %= 2 * Math.PI;
		if (inAngle < 0)
			inAngle += 2 * Math.PI;

		var best:XFLActiveEdge = null;
		var bestAngle:Float = -1;
		for (ae in list) {
			// No need to skip "current" because current does not start at v
			if (ae.angle < inAngle && (best == null || ae.angle > bestAngle)) {
				best = ae;
				bestAngle = ae.angle;
			}
		}
		if (best == null) {
			// wrap around: take the largest angle (last in sorted order)
			best = list[list.length - 1];
		}
		return best;
	}

	function addDir(start:XFLVertex, end:XFLVertex, he:XFLHEdge, reversed:Bool, activeEdges:Array<XFLActiveEdge>,
			outEdges:Map<XFLVertex, Array<XFLActiveEdge>>) {
		var dx = end.x - start.x;
		var dy = end.y - start.y;
		var angle = Math.atan2(dy, dx);
		if (angle < 0)
			angle += 2 * Math.PI;
		var ae = new XFLActiveEdge(start, end, angle, he, reversed);
		activeEdges.push(ae);
		if (!outEdges.exists(start)) {
			outEdges.set(start, []);
		}
		outEdges.get(start).push(ae);
	}

	static function sortByAngle(a:XFLActiveEdge, b:XFLActiveEdge) {
		return a.angle < b.angle ? -1 : (a.angle > b.angle ? 1 : 0);
	}

	public function getFillContours(fill:Int):Array<XFLFillContour> {
		if (!fillContours.exists(fill)) {
			var activeEdges:Array<XFLActiveEdge> = [];
			var outEdges:Map<XFLVertex, Array<XFLActiveEdge>> = new Map();

			for (he in edges) {
				if (he.fillLeft == he.fillRight)
					continue;
				if (he.fillLeft == fill)
					addDir(he.from, he.to, he, false, activeEdges, outEdges);
				if (he.fillRight == fill)
					addDir(he.to, he.from, he, true, activeEdges, outEdges);
			}

			for (list in outEdges)
				list.sort(sortByAngle);

			var contours:Array<XFLFillContour> = [];
			for (start in activeEdges) {
				if (start.used)
					continue;

				var contour:Array<XFLActiveEdge> = [];
				var current:XFLActiveEdge = start;
				while (!current.used) {
					current.used = true;
					contour.push(current); // <-- keep the active edge, not just the segment
					var next = getNext(current, outEdges);
					if (next == null)
						break;
					if (next == start)
						break;
					current = next;
				}
				if (contour.length > 2)
					contours.push(new XFLFillContour(fill, contour));
			}
			fillContours.set(fill, contours);
		}
		return fillContours.get(fill);
	}
}

class XFLActiveEdge {
	public var start:XFLVertex;
	public var end:XFLVertex;
	public var angle:Float; // direction angle from start to end in [0, 2π)
	public var edge:XFLHEdge; // reference to the original half‑edge
	public var used:Bool;
	public var reversed:Bool;

	public function new(start:XFLVertex, end:XFLVertex, angle:Float, edge:XFLHEdge, reversed:Bool) {
		this.start = start;
		this.end = end;
		this.angle = angle;
		this.edge = edge;
		this.reversed = reversed;
	}

	// The segment as it is traversed in this contour, i.e. accounting for orientation.
	public inline function orientedSegment():XFLSegment {
		return reversed ? XFLEdge.reverseSegment(edge.segment) : edge.segment;
	}
}

class XFLFillContour {
	var _segments:Array<XFLSegment>;

	public var fill:Int;
	public var activeEdges:Array<XFLActiveEdge>;

	public var segments(get, never):Array<XFLSegment>;

	public function new(fill:Int, activeEdges:Array<XFLActiveEdge>) {
		this.fill = fill;
		this.activeEdges = activeEdges;
	}

	private function get_segments():Array<XFLSegment> {
		if (_segments == null) {
			_segments = [for (e in activeEdges) e.orientedSegment()];
		}
		return _segments;
	}
}

class XFLMorphSegment {
	public var startPointA:XFLPoint = new XFLPoint();
	public var startPointB:XFLPoint = new XFLPoint();
	public var strokeIndex1:Int = -1;
	public var strokeIndex2:Int = -1;
	public var fillIndex1:Int = -1;
	public var fillIndex2:Int = -1;
	public var curves:Array<XFLMorphCurve> = [];

	public function new() {}
}

class XFLMorphCurve {
	public var anchorPointA:XFLPoint = new XFLPoint();
	public var anchorPointB:XFLPoint = new XFLPoint();
	public var controlPointA:XFLPoint = new XFLPoint();
	public var controlPointB:XFLPoint = new XFLPoint();
	public var isLine:Bool;

	public function new() {}
}

// TIMELINE

class XFLTimeline extends XFLNode {
	public var name:String;
	public var layers:Array<XFLLayer>;
	public var duration:Int;
	public var meta:Map<String, Dynamic>;

	public var frames(get, never):Array<XFLFrame>;
	public var symbol(get, never):XFLSymbol;

	@:noserialize private var _layerMap:Map<Int, XFLLayer>;
	@:noserialize private var _symbol:XFLSymbol;

	public function getLayer(index:Int):XFLLayer {
		if (_layerMap == null) {
			_layerMap = new Map();
			for (layer in layers) {
				_layerMap.set(layer.index, layer);
			}
		}
		return _layerMap.get(index);
	}

	private function get_frames():Array<XFLFrame> {
		var result:Array<XFLFrame> = [];
		for (layer in layers) {
			for (frame in layer.frames) {
				result.push(frame);
			}
		}
		return result;
	}

	private function get_symbol():XFLSymbol {
		return _symbol;
	}

	public function getElements(index:Int):Array<XFLElement> {
		var result:Array<XFLElement> = [];
		for (frame in getFrames(index)) {
			for (element in frame.elements) {
				result.push(element);
			}
		}
		return result;
	}

	public function getFrames(index:Int):Array<XFLFrame> {
		var result:Array<XFLFrame> = [];
		for (layer in layers) {
			var frame = layer.getFrameAt(index);
			if (frame != null) {
				result.push(frame);
			}
		}
		return result;
	}
}

class XFLLayer extends XFLNode {
	public var name:String;
	public var index:Int;
	public var frames:Array<XFLFrame>;
	public var duration:Int; // frame count
	public var visible:Bool = true;
	public var layerType:XFLLayerType = NONE;
	public var parentLayerIndex:Int = -1;

	@:noserialize private var _frameMap:Map<Int, XFLFrame>;
	@:noserialize private var _timeline:XFLTimeline;

	public var children(get, never):Array<XFLLayer>;
	public var parentLayer(get, never):XFLLayer;

	private function get_children():Array<XFLLayer> {
		var children:Array<XFLLayer> = [];
		for (layer in _timeline.layers) {
			if (layer.parentLayerIndex == index) {
				children.push(layer);
			}
		}
		return children;
	}

	private function get_parentLayer():XFLLayer {
		return _timeline.getLayer(parentLayerIndex);
	}

	public function getFrameAt(index:Int):XFLFrame {
		if (_frameMap == null) {
			_frameMap = new Map<Int, XFLFrame>();
			for (frame in frames) {
				for (i in 0...frame.duration) {
					_frameMap.set(frame.index + i, frame);
				}
			}
		}
		return _frameMap.get(index);
	}

	public inline function getFrameAt1(index1:Int):XFLFrame {
		return getFrameAt(index1 - 1);
	}

	private function _fixFrames():Void {
		frames.sort((a, b) -> a.index - b.index);
		for (i in 0...frames.length) {
			var frame = frames[i];
			if (i + 1 < frames.length)
				frame.duration = frames[i + 1].index - frame.index;
			else
				frame.duration = duration - frame.index;
		}
		_frameMap = null;
	}
}

class XFLFrame extends XFLNode {
	public var name:String;
	public var index:Int;
	public var duration:Int;
	public var tween:XFLTween;
	// public var actionScript:String;
	public var actions:Array<XFLAction>;
	public var elements:Array<XFLElement>;
	public var index1(get, never):Int;

	@:noserialize private var _layer:XFLLayer;

	public var firstSymbolInstance(get, never):XFLSymbolInstance;
	public var firstShape(get, never):XFLShape;
	public var firstElement(get, never):XFLElement;
	public var next(get, never):XFLFrame;
	public var prev(get, never):XFLFrame;
	public var layer(get, never):XFLLayer;

	private inline function get_firstSymbolInstance():XFLSymbolInstance {
		return cast getFirstOfType(XFLSymbolInstance);
	}

	private inline function get_firstShape():XFLShape {
		return cast getFirstOfType(XFLShape);
	}

	private inline function get_firstElement():XFLElement {
		return elements[0];
	}

	private inline function get_next():XFLFrame {
		return _layer.getFrameAt(index + duration);
	}

	private inline function get_prev():XFLFrame {
		return _layer.getFrameAt(index - 1);
	}

	private inline function get_layer():XFLLayer {
		return _layer;
	}

	private inline function get_index1():Int {
		return index + 1;
	}

	public function getFirstOfType<T:XFLElement>(type:Class<T>):T {
		for (element in elements) {
			if (Std.isOfType(element, type)) {
				return cast element;
			}
		}
		return null;
	}
}

// STYLES

class XFLFillStyle {
	public var fill:XFLFill;

	public function new(fill:XFLFill = null) {
		this.fill = fill;
	}

	public function copy() {
		return new XFLFillStyle(fill.copy());
	}
}

class XFLFill {
	@:noserialize public var type(default, null):XFLFillType;

	public function new() {}

	public function copy():XFLFill {
		throw "not implemented";
	}

	public function fade(alpha:Float) {
		throw "not implemented";
	}
}

class XFLSolidFill extends XFLFill {
	public var color:String;
	public var alpha:Float;

	public function new(color:String = "#000000", alpha:Float = 1.0) {
		super();
		type = SOLID;
		this.color = color;
		this.alpha = alpha;
	}

	public function toGradientFill(gf:XFLGradientFill) {
		var newGf = gf.copy();
		newGf.colors = [color];
		newGf.alphas = [alpha];
		newGf.ratios = [0];
		return newGf;
	}

	public function lerp(f2:XFLSolidFill, t:Float) {
		color = Utils.lerpColor(color, f2.color, t);
		alpha = Utils.lerp(alpha, f2.alpha, t);
	}

	override function copy() {
		return new XFLSolidFill(color, alpha);
	}

	override function fade(alpha:Float) {
		this.alpha *= alpha;
	}
}

class XFLBitmapFill extends XFLFill {
	public var matrix:XFLMatrix;
	public var bitmapId:Int = -1;

	public function new(matrix:XFLMatrix = null, bitmapId:Int = -1) {
		super();
		type = BITMAP;
		this.matrix = matrix;
		this.bitmapId = bitmapId;
	}

	override function copy() {
		return new XFLBitmapFill(matrix, bitmapId);
	}
}

class XFLGradientFill extends XFLFill {
	public var matrix:XFLMatrix;
	public var gradientType:XFLGradientType;
	public var spreadMethod:XFLSpreadMethod;
	public var interpolationMethod:XFLInterpolationMethod;
	public var colors:Array<String>;
	public var alphas:Array<Float>;
	public var ratios:Array<Float>;

	static var EPS = 1e-6;

	public function new(matrix:XFLMatrix = null, gradientType:XFLGradientType = LINEAR, spreadMethod:XFLSpreadMethod = PAD,
			interpolationMethod:XFLInterpolationMethod = RGB, colors:Array<String> = null, alphas:Array<Float> = null, ratios:Array<Float> = null) {
		super();
		type = GRADIENT;
		this.matrix = matrix != null ? matrix : new XFLMatrix();
		this.gradientType = gradientType;
		this.spreadMethod = spreadMethod;
		this.interpolationMethod = interpolationMethod;
		this.colors = colors != null ? colors : [];
		this.alphas = alphas != null ? alphas : [];
		this.ratios = ratios != null ? ratios : [];
	}

	public function sample(t:Float):{color:String, alpha:Float} {
		var last = ratios.length - 1;
		if (t <= ratios[0])
			return {color: colors[0], alpha: alphas[0]};
		if (t >= ratios[last])
			return {color: colors[last], alpha: alphas[last]};
		for (i in 0...last) {
			var a = ratios[i];
			var b = ratios[i + 1];
			if (t >= a && t <= b) {
				var local = (t - a) / (b - a);
				return {
					color: Utils.lerpColor(colors[i], colors[i + 1], local),
					alpha: Utils.lerp(alphas[i], alphas[i + 1], local)
				};
			}
		}

		return {color: colors[last], alpha: alphas[last]};
	}

	public function lerp(other:XFLGradientFill, t:Float) {
		var merged:Array<Float> = [];
		for (r in ratios)
			merged.push(r);
		for (r in other.ratios)
			merged.push(r);

		merged.sort(Reflect.compare);
		var unique:Array<Float> = [];
		for (r in merged) {
			if (unique.length == 0 || Math.abs(r - unique[unique.length - 1]) > EPS)
				unique.push(r);
		}
		var newColors:Array<String> = [];
		var newAlphas:Array<Float> = [];
		var newRatios:Array<Float> = [];
		for (r in unique) {
			var sa = this.sample(r);
			var sb = other.sample(r);
			newColors.push(Utils.lerpColor(sa.color, sb.color, t));
			newAlphas.push(Utils.lerp(sa.alpha, sb.alpha, t));
			newRatios.push(r);
		}
		matrix.lerp(other.matrix, t);
		colors = newColors;
		alphas = newAlphas;
		ratios = newRatios;
	}

	override function copy() {
		return new XFLGradientFill(matrix.copy(), gradientType, spreadMethod, interpolationMethod, colors.copy(), alphas.copy(), ratios.copy());
	}

	override function fade(alpha:Float) {
		for (i in 0...alphas.length) {
			alphas[i] *= alpha;
		}
	}
}

class XFLGradientEntry {
	public var color:String = "#000000";
	public var alpha:Float = 0.0;
	public var ratio:Float = 0.0;

	public function new(color:String = "#000000", alpha:Float = 0.0, ratio:Float = 0.0) {
		this.color = color;
		this.alpha = alpha;
		this.ratio = ratio;
	}

	public function copy() {
		return new XFLGradientEntry(color, alpha, ratio);
	}
}

class XFLStrokeStyle {
	public var type:XFLStrokeType;
	public var fillStyle:XFLFillStyle;
	public var scaleMode:XFLLineScaleMode;
	public var caps:XFLCapsStyle;
	public var joints:XFLJointsStyle;
	public var weight:Float;
	public var miterLimit:Float;
	public var variablePointWidth:XFLVariablePointWidth;

	public function new(type:XFLStrokeType = SOLID, fillStyle:XFLFillStyle = null, scaleMode:XFLLineScaleMode = NORMAL, caps:XFLCapsStyle = ROUND,
			joints:XFLJointsStyle = ROUND, weight:Float = 1.0, miterLimit:Float = 4.0, ?variablePointWidth:XFLVariablePointWidth) {
		this.type = type;
		this.fillStyle = fillStyle != null ? fillStyle : new XFLFillStyle();
		this.scaleMode = scaleMode;
		this.caps = caps;
		this.joints = joints;
		this.weight = weight;
		this.miterLimit = miterLimit;
		this.variablePointWidth = variablePointWidth;
	}

	public function copy() {
		var copy = new XFLStrokeStyle(type, fillStyle.copy(), scaleMode, caps, joints, weight, miterLimit);
		if (variablePointWidth != null)
			copy.variablePointWidth = variablePointWidth.copy();
		return copy;
	}
}

class XFLVariablePointWidth {
	public var markers:Array<XFLVariablePointWidthMarker> = [];

	public function new() {}

	public function copy() {
		var copy = new XFLVariablePointWidth();
		for (marker in markers)
			copy.markers.push(marker.copy());
		return copy;
	}
}

class XFLVariablePointWidthMarker {
	public var position:Float;
	public var left:Float;
	public var right:Float;

	public function new(position:Float, left:Float, right:Float) {
		this.position = position;
		this.left = left;
		this.right = right;
	}

	public function copy() {
		return new XFLVariablePointWidthMarker(position, left, right);
	}
}

// TWEENS

class XFLTween {
	public var easing:Array<XFLEase>;

	private var _easingMap:Map<XFLEaseTarget, XFLEase>;

	@:noserialize public var type(default, null):XFLTweenType;

	public function new() {}

	public function evaluateEase(target:XFLEaseTarget, t:Float):Float {
		var ease = getEase(target);
		return ease != null ? ease.evaluate(t) : t;
	}

	public function getEase(target:XFLEaseTarget):XFLEase {
		if (_easingMap == null) {
			_easingMap = new Map();
			if (easing != null) {
				for (ease in easing) {
					if (ease.target == ALL) {
						_easingMap.set(POSITION, ease);
						_easingMap.set(SCALE, ease);
						_easingMap.set(ROTATION, ease);
						_easingMap.set(COLORS, ease);
						_easingMap.set(FILTERS, ease);
					}
					_easingMap.set(ease.target, ease);
				}
			}
		}
		return _easingMap.get(target);
	}
}

class XFLShapeTween extends XFLTween {
	public var morphSegments:Array<XFLMorphSegment> = [];
	public var shapeA(get, never):XFLShape;
	public var shapeB(get, never):XFLShape;

	var _shapeA:XFLShape;
	var _shapeB:XFLShape;

	public function new() {
		type = SHAPE;
		super();
	}

	function get_shapeA():XFLShape {
		if (_shapeA == null)
			throw "Shapes must be evaluated first";
		return _shapeA;
	}

	function get_shapeB():XFLShape {
		if (_shapeB == null)
			throw "Shapes must be evaluated first";
		return _shapeB;
	}

	private function _evaluate(fromShape:XFLShape, toShape:XFLShape) {
		if (_shapeA != null)
			return;
		_shapeA = new XFLShape();
		_shapeB = new XFLShape();

		// slot*  : combined-morph-table slot -> actual fill
		// hits*  : how many morph segments have matched a given source edge
		// fill*  : dedupe actual fills into the destination's fillStyles
		var slotA = new Map<Int, XFLFillStyle>();
		var slotB = new Map<Int, XFLFillStyle>();
		var hitsA = new Map<XFLEdge, Int>();
		var hitsB = new Map<XFLEdge, Int>();
		var fillA = new Map<XFLFillStyle, Int>();
		var fillB = new Map<XFLFillStyle, Int>();
		var strokeA = new Map<XFLStrokeStyle, Int>();
		var strokeB = new Map<XFLStrokeStyle, Int>();

		for (s in morphSegments) {
			var edgeA = buildEdgeA(s);
			var edgeB = buildEdgeB(s);
			_shapeA.edges.push(edgeA);
			_shapeB.edges.push(edgeB);
			var srcA = findMatchingEdge(fromShape, edgeA.segments);
			var srcB = findMatchingEdge(toShape, edgeB.segments);
			var sideA = resolveSide(srcA, hitsA);
			var sideB = resolveSide(srcB, hitsB);

			if (s.fillIndex1 != -1) {
				if (!slotA.exists(s.fillIndex1) && srcA != null)
					slotA.set(s.fillIndex1, pickFill(fromShape, srcA, sideA));
				var f = slotA.get(s.fillIndex1);
				if (f != null)
					setFill(edgeA, sideA, internFill(_shapeA, f, fillA));
			}
			if (s.fillIndex2 != -1) {
				if (!slotB.exists(s.fillIndex2) && srcB != null)
					slotB.set(s.fillIndex2, pickFill(toShape, srcB, sideB));
				var f = slotB.get(s.fillIndex2);
				if (f != null)
					setFill(edgeB, sideB, internFill(_shapeB, f, fillB));
			}

			if (s.strokeIndex1 != -1 && s.strokeIndex1 < fromShape.strokeStyles.length)
				edgeA.strokeStyle = internStroke(_shapeA, fromShape.strokeStyles[s.strokeIndex1], strokeA);
			if (s.strokeIndex2 != -1 && s.strokeIndex2 < toShape.strokeStyles.length)
				edgeB.strokeStyle = internStroke(_shapeB, toShape.strokeStyles[s.strokeIndex2], strokeB);
		}
	}

	public function evaluate(fromShape:XFLShape, toShape:XFLShape, t:Float) {
		if (fromShape == null)
			return null;
		if (t == 0 || toShape == null)
			return fromShape.copy();
		else if (t == 1)
			return toShape.copy();

		_evaluate(fromShape, toShape);
		t = evaluateEase(POSITION, t);

		var result = new XFLShape();
		var fillCache = new Map<String, Int>();
		var strokeCache = new Map<String, Int>();

		for (i in 0..._shapeA.edges.length) {
			var edgeA = _shapeA.edges[i];
			var edgeB = _shapeB.edges[i];

			var areaA = loopSignedArea(edgeA.segments);
			var areaB = loopSignedArea(edgeB.segments);
			var sameWinding = (areaA >= 0) == (areaB >= 0);
			var bSegs = sameWinding ? edgeB.segments : reverseLoop(edgeB.segments);

			// If we reversed B's loop, its fill sides swap too.
			var bF0 = sameWinding ? edgeB.fillStyle0 : edgeB.fillStyle1;
			var bF1 = sameWinding ? edgeB.fillStyle1 : edgeB.fillStyle0;

			var newEdge = new XFLEdge();
			for (k in 0...edgeA.segments.length)
				newEdge.segments.push(lerpSegment(edgeA.segments[k], bSegs[k], t));

			newEdge.fillStyle0 = resolveFill(edgeA.fillStyle0, bF0, _shapeA, _shapeB, t, result, fillCache);
			newEdge.fillStyle1 = resolveFill(edgeA.fillStyle1, bF1, _shapeA, _shapeB, t, result, fillCache);
			newEdge.strokeStyle = resolveStroke(edgeA.strokeStyle, edgeB.strokeStyle, _shapeA, _shapeB, t, result, strokeCache);

			result.edges.push(newEdge);
		}

		return result;
	}

	static function resolveFill(a:Int, b:Int, shapeA:XFLShape, shapeB:XFLShape, t:Float, result:XFLShape, cache:Map<String, Int>):Int {
		if (a == -1 && b == -1)
			return -1;
		var k = a + "," + b;
		if (cache.exists(k))
			return cache.get(k);
		var fa = a == -1 ? null : shapeA.fillStyles[a];
		var fb = b == -1 ? null : shapeB.fillStyles[b];
		result.fillStyles.push(lerpFillStyle(fa, fb, t));
		var idx = result.fillStyles.length - 1;
		cache.set(k, idx);
		return idx;
	}

	static function resolveStroke(a:Int, b:Int, shapeA:XFLShape, shapeB:XFLShape, t:Float, result:XFLShape, cache:Map<String, Int>):Int {
		if (a == -1 && b == -1)
			return -1;
		var k = a + "," + b;
		if (cache.exists(k))
			return cache.get(k);
		var sa = a == -1 ? null : shapeA.strokeStyles[a];
		var sb = b == -1 ? null : shapeB.strokeStyles[b];
		result.strokeStyles.push(lerpStrokeStyle(sa, sb, t));
		var idx = result.strokeStyles.length - 1;
		cache.set(k, idx);
		return idx;
	}

	// Signed area of a closed loop of segments. Positive and negative mean
	// opposite winding; only the sign matters here.
	static function loopSignedArea(segs:Array<XFLSegment>):Float {
		var a = 0.0;
		for (s in segs)
			switch (s) {
				case LINE(x0, y0, x1, y1):
					a += x0 * y1 - x1 * y0;
				case CURVE(x0, y0, x1, y1, x2, y2):
					a += (x0 * y1 - x1 * y0 + x1 * y2 - x2 * y1 + x2 * y0 - x0 * y2) * (2 / 3);
			}
		return a;
	}

	// Reverse both the order and each segment's direction.
	static function reverseLoop(segs:Array<XFLSegment>):Array<XFLSegment> {
		var out = [];
		var k = segs.length;
		while (k-- > 0)
			out.push(XFLEdge.reverseSegment(segs[k]));
		return out;
	}

	public static function lerpSegment(a:XFLSegment, b:XFLSegment, t:Float) {
		switch (a) {
			case LINE(ax0, ay0, ax1, ay1):
				switch (b) {
					case LINE(bx0, by0, bx1, by1):
						var x0 = Utils.lerp(ax0, bx0, t);
						var y0 = Utils.lerp(ay0, by0, t);
						var x1 = Utils.lerp(ax1, bx1, t);
						var y1 = Utils.lerp(ay1, by1, t);
						return LINE(x0, y0, x1, y1);
					case CURVE(bx0, by0, bx1, by1, bx2, by2):
						var acx = (ax0 + ax1) * 0.5;
						var acy = (ay0 + ay1) * 0.5;
						var x0 = Utils.lerp(ax0, bx0, t);
						var y0 = Utils.lerp(ay0, by0, t);
						var x1 = Utils.lerp(acx, bx1, t);
						var y1 = Utils.lerp(acy, by1, t);
						var x2 = Utils.lerp(ax1, bx2, t);
						var y2 = Utils.lerp(ay1, by2, t);
						return CURVE(x0, y0, x1, y1, x2, y2);
				}

			case CURVE(ax0, ay0, ax1, ay1, ax2, ay2):
				switch (b) {
					case CURVE(bx0, by0, bx1, by1, bx2, by2):
						var x0 = Utils.lerp(ax0, bx0, t);
						var y0 = Utils.lerp(ay0, by0, t);
						var x1 = Utils.lerp(ax1, bx1, t);
						var y1 = Utils.lerp(ay1, by1, t);
						var x2 = Utils.lerp(ax2, bx2, t);
						var y2 = Utils.lerp(ay2, by2, t);
						return CURVE(x0, y0, x1, y1, x2, y2);
					case LINE(bx0, by0, bx1, by1):
						var bcx = (bx0 + bx1) * 0.5;
						var bcy = (by0 + by1) * 0.5;
						var x0 = Utils.lerp(ax0, bx0, t);
						var y0 = Utils.lerp(ay0, by0, t);
						var x1 = Utils.lerp(ax1, bcx, t);
						var y1 = Utils.lerp(ay1, bcy, t);
						var x2 = Utils.lerp(ax2, bx1, t);
						var y2 = Utils.lerp(ay2, by1, t);
						return CURVE(x0, y0, x1, y1, x2, y2);
				}
		}
		throw "Unexpected segment type";
	}

	public static function lerpFillStyle(fillStyleA:XFLFillStyle, fillStyleB:XFLFillStyle, t:Float) {
		if (fillStyleA == null && fillStyleB == null)
			throw 'XFL: Unexpected null fill style';
		if (fillStyleA == null) {
			fillStyleA = fillStyleB.copy();
			fillStyleA.fill.fade(0);
		}
		if (fillStyleB == null) {
			fillStyleB = fillStyleA.copy();
			fillStyleB.fill.fade(0);
		}
		var result = new XFLFillStyle();
		var fillAType = fillStyleA.fill.type;
		var fillBType = fillStyleB.fill.type;
		switch (fillAType) {
			case SOLID:
				var fillA:XFLSolidFill = cast fillStyleA.fill;
				switch (fillBType) {
					case SOLID:
						var fillB:XFLSolidFill = cast fillStyleB.fill;
						var newFill = fillA.copy();
						newFill.lerp(fillB, t);
						result.fill = newFill;
					case GRADIENT:
						var fillB:XFLGradientFill = cast fillStyleB.fill;
						var newFill = fillA.toGradientFill(fillB);
						newFill.lerp(fillB, t);
						result.fill = newFill;
					default:
				}
			case GRADIENT:
				var fillA:XFLGradientFill = cast fillStyleA.fill;
				switch (fillBType) {
					case SOLID:
						var fillB:XFLSolidFill = cast fillStyleB.fill;
						var newFill = fillA.copy();
						newFill.lerp(fillB.toGradientFill(fillA), t);
						result.fill = newFill;
					case GRADIENT:
						var fillB:XFLGradientFill = cast fillStyleB.fill;
						var newFill = fillA.copy();
						newFill.lerp(fillB, t);
						result.fill = newFill;
					default:
				}
			case BITMAP:
			default:
		}
		return result;
	}

	public static function lerpStrokeStyle(strokeStyleA:XFLStrokeStyle, strokeStyleB:XFLStrokeStyle, t:Float) {
		if (strokeStyleA == null) {
			strokeStyleA = strokeStyleB.copy();
			strokeStyleA.weight = 0;
			strokeStyleA.fillStyle.fill.fade(0);
		}
		if (strokeStyleB == null) {
			strokeStyleB = strokeStyleA.copy();
			strokeStyleB.weight = 0;
			strokeStyleB.fillStyle.fill.fade(0);
		}
		var result = strokeStyleA.copy();
		result.weight = Utils.lerp(strokeStyleA.weight, strokeStyleB.weight, t);
		result.fillStyle = lerpFillStyle(strokeStyleA.fillStyle, strokeStyleB.fillStyle, t);
		return result;
	}

	// -------- geometry --------

	static function buildEdgeA(s:XFLMorphSegment):XFLEdge {
		var edge = new XFLEdge();
		var last = s.startPointA;
		for (c in s.curves) {
			if (c.isLine)
				edge.segments.push(LINE(last.x, last.y, c.anchorPointA.x, c.anchorPointA.y));
			else
				edge.segments.push(CURVE(last.x, last.y, c.controlPointA.x, c.controlPointA.y, c.anchorPointA.x, c.anchorPointA.y));
			last = c.anchorPointA;
		}
		return edge;
	}

	static function buildEdgeB(s:XFLMorphSegment):XFLEdge {
		var edge = new XFLEdge();
		var last = s.startPointB;
		for (c in s.curves) {
			if (c.isLine)
				edge.segments.push(LINE(last.x, last.y, c.anchorPointB.x, c.anchorPointB.y));
			else
				edge.segments.push(CURVE(last.x, last.y, c.controlPointB.x, c.controlPointB.y, c.anchorPointB.x, c.anchorPointB.y));
			last = c.anchorPointB;
		}
		return edge;
	}

	// -------- fill resolution --------
	// Which side of a source edge this morph segment refers to.
	// Single-sided edges are pinned to their only side; two-sided edges
	// hand out 0 on the first hit and 1 on the next.
	static function resolveSide(src:XFLEdge, hits:Map<XFLEdge, Int>):Int {
		if (src == null)
			return 0;
		if (src.fillStyle0 == -1)
			return 1;
		if (src.fillStyle1 == -1)
			return 0;
		var h = hits.exists(src) ? hits.get(src) : 0;
		hits.set(src, h + 1);
		return h == 0 ? 0 : 1;
	}

	static function pickFill(src:XFLShape, edge:XFLEdge, side:Int):XFLFillStyle {
		var idx = side == 1 ? edge.fillStyle1 : edge.fillStyle0;
		if (idx == -1)
			idx = side == 1 ? edge.fillStyle0 : edge.fillStyle1;
		return idx == -1 ? null : src.fillStyles[idx];
	}

	inline static function setFill(edge:XFLEdge, side:Int, idx:Int) {
		if (side == 1)
			edge.fillStyle1 = idx;
		else
			edge.fillStyle0 = idx;
	}

	// -------- dedup --------

	static function internFill(dest:XFLShape, fill:XFLFillStyle, map:Map<XFLFillStyle, Int>):Int {
		if (fill == null)
			return -1;
		if (map.exists(fill))
			return map.get(fill);
		dest.fillStyles.push(fill);
		var i = dest.fillStyles.length - 1;
		map.set(fill, i);
		return i;
	}

	static function internStroke(dest:XFLShape, s:XFLStrokeStyle, map:Map<XFLStrokeStyle, Int>):Int {
		if (s == null)
			return -1;
		if (map.exists(s))
			return map.get(s);
		dest.strokeStyles.push(s);
		var i = dest.strokeStyles.length - 1;
		map.set(s, i);
		return i;
	}

	// -------- loop matching --------

	static function findMatchingEdge(src:XFLShape, segs:Array<XFLSegment>):XFLEdge {
		for (e in src.edges)
			if (sameLoop(e.segments, segs))
				return e;
		return null;
	}

	static function sameLoop(a:Array<XFLSegment>, b:Array<XFLSegment>, eps:Float = 0.01):Bool {
		if (a.length == 0 || a.length != b.length)
			return false;
		if (matchAligned(a, b, eps))
			return true;
		for (o in 1...b.length)
			if (matchAligned(a, rotateSegments(b, o), eps))
				return true;

		var rb = XFLEdge.reverseSegments(b);
		if (matchAligned(a, rb, eps))
			return true;
		for (o in 1...rb.length)
			if (matchAligned(a, rotateSegments(rb, o), eps))
				return true;
		return false;
	}

	static function matchAligned(a:Array<XFLSegment>, b:Array<XFLSegment>, eps:Float):Bool {
		for (i in 0...a.length)
			if (!segmentMatch(a[i], b[i], eps))
				return false;
		return true;
	}

	static function segmentMatch(a:XFLSegment, b:XFLSegment, eps:Float):Bool {
		return switch a {
			case LINE(ax0, ay0, ax1, ay1):
				switch b {
					case LINE(bx0, by0, bx1, by1): near(ax0, bx0, eps) && near(ay0, by0, eps) && near(ax1, bx1, eps) && near(ay1, by1, eps);
					case _: false;
				}
			case CURVE(ax0, ay0, acx, acy, ax1, ay1):
				switch b {
					case CURVE(bx0, by0, bcx, bcy, bx1, by1):
						near(ax0, bx0, eps)
						&& near(ay0, by0, eps)
						&& near(acx, bcx, eps)
						&& near(acy, bcy, eps)
						&& near(ax1, bx1, eps)
						&& near(ay1, by1, eps);
					case _: false;
				}
		};
	}

	inline static function near(a:Float, b:Float, eps:Float):Bool
		return Math.abs(a - b) < eps;

	static function rotateSegments(segs:Array<XFLSegment>, n:Int):Array<XFLSegment> {
		var len = segs.length;
		var out = [];
		for (i in 0...len)
			out.push(segs[(i + n) % len]);
		return out;
	}
}

class XFLMotionTween extends XFLTween {}

class XFLClassicTween extends XFLTween {
	public var rotation:XFLTweenRotation = AUTO;
	public var numRotations:Int = 0;

	public function new() {
		type = CLASSIC;
		super();
	}

	public function evaluate(instanceA:XFLSymbolInstance, instanceB:XFLSymbolInstance, t:Float, smoothScaleFlips:Bool = true) {
		if (instanceA == null)
			return null;
		if (t == 0 || instanceB == null)
			return instanceA.copy();
		else if (t == 1)
			return instanceB.copy();
		if (instanceB == null)
			return instanceA.copy();

		var result = instanceA.copy();
		if (instanceA.symbolId != instanceB.symbolId) {
			trace('Tween symbols mismatch: ${instanceA.symbolId} != ${instanceB.symbolId}');
		}
		if (instanceA.matrix != null || instanceB.matrix != null) {
			var tPosition = evaluateEase(POSITION, t);
			var tRotation = evaluateEase(ROTATION, t);
			var tScale = evaluateEase(SCALE, t);
			result.matrix = XFLMatrix.lerpTRS(instanceA.matrix, instanceA.origin, instanceB.matrix, instanceB.origin, tPosition, tRotation, tScale, rotation,
				numRotations, new XFLMatrix(), smoothScaleFlips);
		}
		if (instanceA.colorTransform != null || instanceB.colorTransform != null) {
			var tColors = evaluateEase(COLORS, t);
			result.colorTransform = XFLColorTransform.lerp(instanceA.colorTransform, instanceB.colorTransform, tColors, new XFLColorTransform());
		}
		if (instanceA.filters != null || instanceB.filters != null) {
			var tFilters = evaluateEase(FILTERS, t);
			result.filters = XFLFilter.lerpFilters(instanceA.filters, instanceB.filters, tFilters);
		}
		return result;
	}
}

// GEOMETRY

class XFLPoint {
	public var x:Float = 0.0;
	public var y:Float = 0.0;

	public static var pool:Pool<XFLPoint> = new Pool<XFLPoint>(() -> new XFLPoint(), (p) -> p.setTo(0, 0));

	public function new(x:Float = 0, y:Float = 0) {
		this.setTo(x, y);
	}

	public function copy():XFLPoint {
		return new XFLPoint(x, y);
	}

	public function setTo(x:Float, y:Float) {
		this.x = x;
		this.y = y;
		return this;
	}

	public function equals(other:XFLPoint):Bool {
		return x == other.x && y == other.y;
	}

	public function scale(scale:Float) {
		x *= scale;
		y *= scale;
		return this;
	}

	public function toString():String {
		return "XFLPoint(" + x + " " + y + ")";
	}

	public static function distance(a:XFLPoint, b:XFLPoint):Float {
		return Math.sqrt((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y));
	}
}

class XFLRectangle {
	public var x:Float = 0.0;
	public var y:Float = 0.0;
	public var width:Float = 0.0;
	public var height:Float = 0.0;

	public var area(get, never):Float;
	public var perimeter(get, never):Float;
	public var left(get, set):Float;
	public var top(get, set):Float;
	public var right(get, set):Float;
	public var bottom(get, set):Float;

	public function new(x:Float = 0, y:Float = 0, width:Float = 0, height:Float = 0) {
		setTo(x, y, width, height);
	}

	public inline function setTo(x:Float, y:Float, width:Float, height:Float) {
		this.x = x;
		this.y = y;
		this.width = width;
		this.height = height;
	}

	public function expand(x:Float, y:Float, width:Float = 0, height:Float = 0) {
		if (Math.isNaN(x) || Math.isNaN(y))
			throw "NaN";
		if (Math.isNaN(this.x) || Math.isNaN(this.y) || Math.isNaN(this.width) || Math.isNaN(this.height)) {
			this.x = x;
			this.y = y;
			this.width = 0;
			this.height = 0;
			return;
		}

		var cacheRight = right;
		var cacheBottom = bottom;

		if (this.x > x) {
			this.x = x;
			this.width = cacheRight - x;
		}
		if (this.y > y) {
			this.y = y;
			this.height = cacheBottom - y;
		}
		if (cacheRight < x + width)
			this.width = x + width - this.x;
		if (cacheBottom < y + height)
			this.height = y + height - this.y;
	}

	public function expandRect(rect:XFLRectangle) {
		expand(rect.x, rect.y, rect.width, rect.height);
	}

	public function toString():String {
		return "XFLRectangle(" + x + " " + y + " " + width + " " + height + ")";
	}

	public static function difference(rect1:XFLRectangle, rect2:XFLRectangle, result:XFLRectangle) {
		result.x = rect1.x - rect2.x;
		result.y = rect1.y - rect2.y;
		result.width = rect1.right - rect2.right;
		result.height = rect1.bottom - rect2.bottom;
		return result;
	}

	// ---------------------------------------------------------------------------

	private inline function get_left():Float {
		return x;
	}

	private inline function set_left(value:Float) {
		return x = value;
	}

	private inline function get_top():Float {
		return y;
	}

	private inline function set_top(value:Float) {
		return y = value;
	}

	private inline function get_right():Float {
		return x + width;
	}

	private inline function set_right(value:Float):Float {
		width = value - x;
		return value;
	}

	private function get_bottom():Float {
		return y + height;
	}

	private inline function set_bottom(value:Float):Float {
		height = value - y;
		return value;
	}

	private inline function get_area():Float {
		return width * height;
	}

	private inline function get_perimeter():Float {
		return 2 * (width + height);
	}
}

class XFLMatrix {
	public var a:Float = 1.0;
	public var b:Float = 0.0;
	public var c:Float = 0.0;
	public var d:Float = 1.0;
	public var tx:Float = 0.0;
	public var ty:Float = 0.0;
	public var isIdentity(get, never):Bool;

	public static var empty:XFLMatrix = new XFLMatrix();
	public static var pool:Pool<XFLMatrix> = new Pool<XFLMatrix>(() -> new XFLMatrix(), (m) -> m.identity());

	public function new(a:Float = 1, b:Float = 0, c:Float = 0, d:Float = 1, tx:Float = 0, ty:Float = 0) {
		setTo(a, b, c, d, tx, ty);
	}

	public function copy():XFLMatrix {
		return new XFLMatrix(a, b, c, d, tx, ty);
	}

	public function identity():XFLMatrix {
		return setTo(1, 0, 0, 1, 0, 0);
	}

	public inline function setTo(a:Float, b:Float, c:Float, d:Float, tx:Float, ty:Float):XFLMatrix {
		this.a = a;
		this.b = b;
		this.c = c;
		this.d = d;
		this.tx = tx;
		this.ty = ty;
		return this;
	}

	public inline function fromComponents(x:Float, y:Float, rotation:Float, scaleX:Float, scaleY:Float, skew:Float):XFLMatrix {
		var cos = Math.cos(rotation);
		var sin = Math.sin(rotation);
		var tanSkew = Math.tan(skew);
		var a = cos * scaleX;
		var b = sin * scaleX;
		var c = -sin * scaleY + tanSkew * cos * scaleY;
		var d = cos * scaleY + tanSkew * sin * scaleY;
		setTo(a, b, c, d, x, y);
		return this;
	}

	public function copyFrom(matrix:XFLMatrix):XFLMatrix {
		setTo(matrix.a, matrix.b, matrix.c, matrix.d, matrix.tx, matrix.ty);
		return this;
	}

	public function applyOrigin(ox:Float, oy:Float) {
		if (ox != 0 || oy != 0) {
			tx += ox - (ox * a + oy * c);
			ty += oy - (ox * b + oy * d);
		}
		return this;
	}

	public function invert():XFLMatrix {
		var norm = a * d - b * c;
		if (norm == 0) {
			a = b = c = d = 0;
			tx = -tx;
			ty = -ty;
		} else {
			norm = 1.0 / norm;
			var a1 = d * norm;
			d = a * norm;
			a = a1;
			b *= -norm;
			c *= -norm;
			var tx1 = -a * tx - c * ty;
			ty = -b * tx - d * ty;
			tx = tx1;
		}
		return this;
	}

	private function get_isIdentity():Bool {
		return a == 1 && b == 0 && c == 0 && d == 1 && tx == 0 && ty == 0;
	}

	public function toString():String {
		return "XFLMatrix(" + a + " " + b + " " + c + " " + d + " " + tx + " " + ty + ")";
	}

	public function multiply(m:XFLMatrix):XFLMatrix {
		var a1 = a * m.a + b * m.c;
		b = a * m.b + b * m.d;
		a = a1;

		var c1 = c * m.a + d * m.c;
		d = c * m.b + d * m.d;
		c = c1;

		var tx1 = tx * m.a + ty * m.c + m.tx;
		ty = tx * m.b + ty * m.d + m.ty;
		tx = tx1;
		return this;
	}

	public function lerp(m2:XFLMatrix, t:Float):XFLMatrix {
		a = Utils.lerp(a, m2.a, t);
		b = Utils.lerp(b, m2.b, t);
		c = Utils.lerp(c, m2.c, t);
		d = Utils.lerp(d, m2.d, t);
		tx = Utils.lerp(tx, m2.tx, t);
		ty = Utils.lerp(ty, m2.ty, t);
		return this;
	}

	public static function lerpTRS(m1:XFLMatrix, origin1:XFLPoint, m2:XFLMatrix, origin2:XFLPoint, tPosition:Float, tRotation:Float, tScale:Float,
			rotation:XFLTweenRotation, numRotations:Int, target:XFLMatrix, smoothScaleFlips:Bool = false):XFLMatrix {
		var t1 = XFLTransformComponents.pool.get();
		var t2 = XFLTransformComponents.pool.get();
		var temp = XFLMatrix.pool.get();
		temp.copyFrom(m1);
		temp.applyOrigin(-origin1.x, -origin1.y);
		t1.fromMatrix(temp);
		temp.copyFrom(m2);
		temp.applyOrigin(-origin2.x, -origin2.y);
		t2.fromMatrix(temp);

		var x = Utils.lerp(t1.x, t2.x, tPosition);
		var y = Utils.lerp(t1.y, t2.y, tPosition);
		var rotation = Utils.lerpRotation(t1.rotation, t2.rotation, tRotation, rotation, numRotations);

		var scaleX:Float;
		var scaleY:Float;
		if (smoothScaleFlips) {
			// Flip‑aware interpolation: smooth magnitude, sign flip at midpoint
			var sx1 = t1.scaleX;
			var sx2 = t2.scaleX;
			var sy1 = t1.scaleY;
			var sy2 = t2.scaleY;

			var flipX = (sx1 * sx2 < 0);
			var flipY = (sy1 * sy2 < 0);

			var absSx = Utils.lerp(Math.abs(sx1), Math.abs(sx2), tScale);
			var absSy = Utils.lerp(Math.abs(sy1), Math.abs(sy2), tScale);

			var signX = flipX ? (tScale >= 0.5 ? sign(sx2) : sign(sx1)) : sign(sx1);
			var signY = flipY ? (tScale >= 0.5 ? sign(sy2) : sign(sy1)) : sign(sy1);

			scaleX = absSx * signX;
			scaleY = absSy * signY;
		} else {
			// Original linear interpolation
			scaleX = Utils.lerp(t1.scaleX, t2.scaleX, tScale);
			scaleY = Utils.lerp(t1.scaleY, t2.scaleY, tScale);
		}

		var skew = Utils.lerp(t1.skew, t2.skew, tScale);

		var m = target.fromComponents(x, y, rotation, scaleX, scaleY, skew);

		var ox = Utils.lerp(origin1.x, origin2.x, tPosition);
		var oy = Utils.lerp(origin1.y, origin2.y, tPosition);
		m.applyOrigin(ox, oy);

		XFLMatrix.pool.release(temp);
		XFLTransformComponents.pool.release(t1);
		XFLTransformComponents.pool.release(t2);

		return m;
	}

	private static inline function sign(v:Float):Int {
		return v > 0 ? 1 : (v < 0 ? -1 : 0);
	}
}

class XFLTransformComponents {
	public var x:Float = 0.0;
	public var y:Float = 0.0;
	public var rotation:Float = 0.0;
	public var scaleX:Float = 1.0;
	public var scaleY:Float = 1.0;
	public var skew:Float = 0.0;

	public static var pool:Pool<XFLTransformComponents> = new Pool<XFLTransformComponents>(() -> new XFLTransformComponents(), (t) -> t.identity());

	public function new(x:Float = 0, y:Float = 0, rotation:Float = 0, scaleX:Float = 1, scaleY:Float = 1, skew:Float = 0) {
		setTo(x, y, rotation, scaleX, scaleY, skew);
	}

	public inline function setTo(x:Float, y:Float, rotation:Float, scaleX:Float, scaleY:Float, skew:Float) {
		this.x = x;
		this.y = y;
		this.rotation = rotation;
		this.scaleX = scaleX;
		this.scaleY = scaleY;
		this.skew = skew;
	}

	public inline function identity() {
		setTo(0, 0, 0, 1, 1, 0);
	}

	public inline function fromMatrix(matrix:XFLMatrix):XFLTransformComponents {
		var a = matrix.a;
		var b = matrix.b;
		var c = matrix.c;
		var d = matrix.d;
		var tx = matrix.tx;
		var ty = matrix.ty;

		var scaleX = Math.sqrt(a * a + b * b);

		if (scaleX != 0) {
			a /= scaleX;
			b /= scaleX;
		}

		var skew = a * c + b * d;

		c -= a * skew;
		d -= b * skew;

		var scaleY = Math.sqrt(c * c + d * d);

		if (scaleY != 0) {
			c /= scaleY;
			d /= scaleY;
			skew /= scaleY;
		}

		// preserve reflection
		var det = matrix.a * matrix.d - matrix.b * matrix.c;
		if (det < 0) {
			scaleX = -scaleX;
			a = -a;
			b = -b;
			skew = -skew;
		}

		var rotation = Math.atan2(b, a);
		skew = Math.atan(skew);

		setTo(tx, ty, rotation, scaleX, scaleY, skew);
		return this;
	}

	public function toString() {
		return "XFLTransformComponents(" + x + " " + y + " " + rotation + " " + scaleX + " " + scaleY + " " + skew + ")";
	}
}

class XFLColorTransform {
	public var alphaMultiplier:Float = 1;
	public var redMultiplier:Float = 1;
	public var greenMultiplier:Float = 1;
	public var blueMultiplier:Float = 1;
	public var alphaOffset:Int = 0;
	public var redOffset:Int = 0;
	public var greenOffset:Int = 0;
	public var blueOffset:Int = 0;

	public static var empty:XFLColorTransform = new XFLColorTransform();

	public static var pool:Pool<XFLColorTransform> = new Pool<XFLColorTransform>(() -> new XFLColorTransform(), (ct) -> ct.identity());

	public function new(alphaMultiplier:Float = 1, redMultiplier:Float = 1, greenMultiplier:Float = 1, blueMultiplier:Float = 1, alphaOffset:Int = 0,
			redOffset:Int = 0, greenOffset:Int = 0, blueOffset:Int = 0) {
		setTo(alphaMultiplier, redMultiplier, greenMultiplier, blueMultiplier, alphaOffset, redOffset, greenOffset, blueOffset);
	}

	public function copy():XFLColorTransform {
		return new XFLColorTransform(alphaMultiplier, redMultiplier, greenMultiplier, blueMultiplier, alphaOffset, redOffset, greenOffset, blueOffset);
	}

	public function identity() {
		setTo(1, 1, 1, 1, 0, 0, 0, 0);
		return this;
	}

	public inline function setTo(alphaMultiplier:Float, redMultiplier:Float, greenMultiplier:Float, blueMultiplier:Float, alphaOffset:Int, redOffset:Int,
			greenOffset:Int, blueOffset:Int) {
		this.alphaMultiplier = alphaMultiplier;
		this.redMultiplier = redMultiplier;
		this.greenMultiplier = greenMultiplier;
		this.blueMultiplier = blueMultiplier;
		this.alphaOffset = alphaOffset;
		this.redOffset = redOffset;
		this.greenOffset = greenOffset;
		this.blueOffset = blueOffset;
	}

	public static function fromTint(tintColor:String, tintMultiplier:Float):XFLColorTransform {
		var color = tintColor == null ? 0 : Utils.hexStringToInt(tintColor);
		var r = (color >> 16) & 0xFF;
		var g = (color >> 8) & 0xFF;
		var b = color & 0xFF;
		var ct = new XFLColorTransform();
		ct.redMultiplier = 1 - tintMultiplier;
		ct.greenMultiplier = 1 - tintMultiplier;
		ct.blueMultiplier = 1 - tintMultiplier;
		ct.redOffset = Std.int(r * tintMultiplier);
		ct.greenOffset = Std.int(g * tintMultiplier);
		ct.blueOffset = Std.int(b * tintMultiplier);
		return ct;
	}

	public static function fromColor(color:String, alpha:Float = 1.0):XFLColorTransform {
		var color = Utils.hexStringToInt(color);
		var r = (color >> 16) & 0xFF;
		var g = (color >> 8) & 0xFF;
		var b = color & 0xFF;
		var ct = new XFLColorTransform();
		ct.alphaMultiplier = alpha;
		ct.redOffset = Std.int(r);
		ct.greenOffset = Std.int(g);
		ct.blueOffset = Std.int(b);
		return ct;
	}

	public static function lerp(c1:XFLColorTransform, c2:XFLColorTransform, t:Float, target:XFLColorTransform):XFLColorTransform {
		c1 = c1 ?? XFLColorTransform.empty;
		c2 = c2 ?? XFLColorTransform.empty;
		var ro = Std.int(Utils.lerp(c1.redOffset, c2.redOffset, t));
		var go = Std.int(Utils.lerp(c1.greenOffset, c2.greenOffset, t));
		var bo = Std.int(Utils.lerp(c1.blueOffset, c2.blueOffset, t));
		var ao = Std.int(Utils.lerp(c1.alphaOffset, c2.alphaOffset, t));
		var rm = Utils.lerp(c1.redMultiplier, c2.redMultiplier, t);
		var gm = Utils.lerp(c1.greenMultiplier, c2.greenMultiplier, t);
		var bm = Utils.lerp(c1.blueMultiplier, c2.blueMultiplier, t);
		var am = Utils.lerp(c1.alphaMultiplier, c2.alphaMultiplier, t);

		target.alphaMultiplier = am;
		target.redMultiplier = rm;
		target.greenMultiplier = gm;
		target.blueMultiplier = bm;
		target.redOffset = ro;
		target.greenOffset = go;
		target.blueOffset = bo;
		target.alphaOffset = ao;
		return target;
	}
}

class XFLFilter {
	public var type:XFLFilterType = UNKNOWN;
	public var params:StringMap<Dynamic> = new StringMap<Dynamic>();

	public static var pool:Pool<XFLFilter> = new Pool<XFLFilter>(() -> new XFLFilter(), (f) -> f.identity());

	public function new(type:XFLFilterType = UNKNOWN) {
		this.type = type;
	}

	public function identity() {
		type = UNKNOWN;
		params.clear();
		return this;
	}

	public static function lerpFilters(f1:Array<XFLFilter>, f2:Array<XFLFilter>, t:Float):Array<XFLFilter> {
		var newFilters:Array<XFLFilter> = [];
		var used = new Map<XFLFilter, Bool>();

		if (f1 == null)
			f1 = [];
		if (f2 == null)
			f2 = [];

		for (a in f1) {
			var params1 = a.params;
			var params2:Map<String, Dynamic> = null;
			for (f in f2) {
				if (f.type != a.type || used.exists(f))
					continue;

				used.set(f, true);
				params2 = f.params;
				break;
			}
			newFilters.push(lerpParams(params1, params2, t, a.type));
		}

		// remaining
		for (b in f2) {
			if (used.exists(b))
				continue;

			newFilters.push(lerpParams(null, b.params, t, b.type));
		}
		return newFilters;
	}

	public static function lerpParams(params1:Map<String, Dynamic>, params2:Map<String, Dynamic>, t:Float, filterType:XFLFilterType):XFLFilter {
		var allParams = new Map<String, Bool>();
		if (params1 != null) {
			for (key in params1.keys()) {
				allParams.set(key, true);
			}
		}
		if (params2 != null) {
			for (key in params2.keys()) {
				allParams.set(key, true);
			}
		}

		var newFilter = new XFLFilter(filterType);

		for (key in allParams.keys()) {
			var value1:Dynamic = params1 != null ? params1.get(key) : null;
			var value2:Dynamic = params2 != null ? params2.get(key) : null;
			if (value1 == null && value2 == null)
				throw 'XFLFilter parameter ${key} is not set in both filters';
			if (value1 == null)
				value1 = getDefaultFilterValue(key, value2);
			if (value2 == null)
				value2 = getDefaultFilterValue(key, value1);
			var lerpValue:Dynamic = null;
			if (Std.isOfType(value1, String) && Std.isOfType(value2, String) && cast(value1, String).charAt(0) == "#") {
				lerpValue = Utils.lerpColor(value1, value2, t);
			} else {
				lerpValue = Utils.lerp(value1, value2, t);
			}
			newFilter.params.set(key, lerpValue);
		}

		return newFilter;
	}

	public static function getDefaultFilterValue(key:String, defaultValue:Dynamic):Dynamic {
		switch (key) {
			case "blurX", "blurY", "strength", "distance":
				return 0;
			default:
				return defaultValue;
		}
	}
}

// EASING

class XFLEase {
	public var target:XFLEaseTarget = ALL;
	public var type:XFLEaseType = CLASSIC;
	public var classicEase:Float = 0;
	public var points:Array<XFLPoint>;

	public function new(target:XFLEaseTarget = ALL, type:XFLEaseType = CLASSIC, classicEase:Float = 0, points:Array<XFLPoint> = null) {
		this.target = target;
		this.type = type;
		this.classicEase = classicEase;
		this.points = points;
	}

	public function evaluate(x:Float):Float {
		switch (type) {
			case CLASSIC:
				if (x == 0 || x == 1)
					return x;
				if (classicEase == 0)
					return x;
				var s = classicEase / 100.0;
				if (s < 0) {
					return x * (x * -s + (1 + s));
				} else {
					return x * ((2 - x) * s + (1 - s));
				}
			case CUSTOM:
				return Utils.evaluateBezier(x, cast points);
			case QUAD_IN:
				return x * x;
			case QUAD_OUT:
				return 1 - (1 - x) * (1 - x);
			case QUAD_IN_OUT:
				return (x < 0.5) ? 2 * x * x : 1 - Math.pow(-2 * x + 2, 2) / 2;
			case CUBIC_IN:
				return x * x * x;
			case CUBIC_OUT:
				return 1 - Math.pow(1 - x, 3);
			case CUBIC_IN_OUT:
				return (x < 0.5) ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2;
			case QUART_IN:
				return x * x * x * x;
			case QUART_OUT:
				return 1 - Math.pow(1 - x, 4);
			case QUART_IN_OUT:
				return (x < 0.5) ? 8 * Math.pow(x, 4) : 1 - Math.pow(-2 * x + 2, 4) / 2;
			case QUINT_IN:
				return Math.pow(x, 5);
			case QUINT_OUT:
				return 1 - Math.pow(1 - x, 5);
			case QUINT_IN_OUT:
				return (x < 0.5) ? 16 * Math.pow(x, 5) : 1 - Math.pow(-2 * x + 2, 5) / 2;
			case SINE_IN:
				return 1 - Math.cos((x * Math.PI) / 2);
			case SINE_OUT:
				return Math.sin((x * Math.PI) / 2);
			case SINE_IN_OUT:
				return -(Math.cos(Math.PI * x) - 1) / 2;
			case BACK_IN:
				return 2.70158 * x * x * x - 1.70158 * x * x;
			case BACK_OUT:
				return 1 + 2.70158 * Math.pow(x - 1, 3) + 1.70158 * Math.pow(x - 1, 2);
			case BACK_IN_OUT:
				return x < 0.5 ? (Math.pow(2 * x,
					2) * (2.5949095 * 2 * x - 1.5949095)) / 2 : (Math.pow(2 * x - 2, 2) * (2.5949095 * (2 * x - 2) + 1.5949095) + 2) / 2;
			case CIRC_IN:
				return 1 - Math.sqrt(1 - x * x);
			case CIRC_OUT:
				return Math.sqrt(1 - Math.pow(x - 1, 2));
			case CIRC_IN_OUT:
				return (x < 0.5) ? (1 - Math.sqrt(1 - Math.pow(2 * x, 2))) / 2 : (Math.sqrt(1 - Math.pow(-2 * x + 2, 2)) + 1) / 2;
			case BOUNCE_IN:
				return 1.0 - bounce(1.0 - x);
			case BOUNCE_OUT:
				return bounce(x);
			case BOUNCE_IN_OUT:
				return (x < 0.5) ? 0.5 * (1.0 - bounce(1.0 - 2.0 * x)) : 0.5 * (1.0 + bounce(2.0 * x - 1.0));
			case ELASTIC_IN:
				return elastic(x, 0);
			case ELASTIC_OUT:
				return elastic(x, 1);
			case ELASTIC_IN_OUT:
				return (x < 0.5) ? 0.5 * elastic(x * 2.0, 1) : 0.5 * elastic(2.0 - x * 2.0, 1) + 1.0;
		}
		return Math.NaN;
	}

	static inline function bounce(x:Float):Float {
		if (x == 0 || x == 1)
			return x;
		var n1 = 7.5625;
		var d1 = 2.75;
		if (x < 1 / d1) {
			return n1 * x * x;
		} else if (x < 2 / d1) {
			x -= 1.5 / d1;
			return n1 * x * x + 0.75;
		} else if (x < 2.5 / d1) {
			x -= 2.25 / d1;
			return n1 * x * x + 0.9375;
		} else {
			x -= 2.625 / d1;
			return n1 * x * x + 0.984375;
		}
	}

	static inline function elastic(x:Float, direction:Int):Float {
		if (x == 0 || x == 1)
			return x;
		var c4 = (2 * Math.PI) / 3;

		if (direction == 1) {
			// OUT
			return Math.pow(2, -10 * x) * Math.sin((x * 10 - 0.75) * c4) + 1;
		} else {
			// IN
			var u = 1.0 - x;
			return 1.0 - (Math.pow(2, -10 * u) * Math.sin((u * 10 - 0.75) * c4) + 1);
		}
	}
}

// TEXT

class XFLTextFormat {
	public var size:Float = 12.0;
	public var alignment:XFLTextAlignment = LEFT;
	public var indent:Float = 0.0;
	public var leftMargin:Float = 0.0;
	public var rightMargin:Float = 0.0;
	public var letterSpacing:Null<Float> = null;
	public var lineSpacing:Null<Float> = null;
	public var lineHeight:Null<Float> = null;
	public var font:String = "ArialMT";
	public var color:String = "#000000";
	public var alpha:Float = 1.0;
	public var kerning:Bool = true;
	public var beginIndex:Int = -1;
	public var endIndex:Int = -1;

	public function new() {}
}

// ENUMS

enum XFLTextFieldType {
	STATIC;
	DYNAMIC;
	INPUT;
}

enum XFLTextAlignment {
	LEFT;
	CENTER;
	RIGHT;
}

enum XFLFilterType {
	BLUR;
	DROP_SHADOW;
	GLOW;
	BEVEL;
	GRADIENT_GLOW;
	GRADIENT_BEVEL;
	ADJUST_COLOR;
	UNKNOWN;
}

enum XFLSegment {
	LINE(x0:Float, y0:Float, x1:Float, y1:Float);
	CURVE(x0:Float, y0:Float, x1:Float, y1:Float, x2:Float, y2:Float);
}

enum XFLSymbolType {
	MOVIE_CLIP;
	GRAPHIC;
	BUTTON;
}

enum XFLSymbolLoop {
	LOOP;
	PLAY_ONCE;
	SINGLE_FRAME;
	PLAY_ONCE_REVERSE;
	LOOP_REVERSE;
}

enum XFLStrokeType {
	SOLID;
	DASHED(length:Int, spacing:Int);
	HATCHED(thickness:XFLHatchedThickness, space:XFLHatchedSpace, jiggle:XFLHatchedJiggle, rotate:XFLHatchedRotate, curve:XFLHatchedCurve,
		length:XFLHatchedLength);
	STIPPLE(dotSize:XFLStippleDotSize, variation:XFLStippleVariation, density:XFLStippleDensity);
	RAGGED(pattern:XFLRaggedPattern, waveHeight:XFLRaggedWaveHeight, waveLength:XFLRaggedWaveLength);
	DOTTED(dotSpace:Int);
}

// @formatter:off
enum XFLHatchedThickness { HAIRLINE; THIN; MEDIUM; THICK; }
enum XFLHatchedSpace { VERY_CLOSE; CLOSE; DISTANT; VERY_DISTANT; }
enum XFLHatchedCurve { STRAIGHT; SLIGHT_CURVE; MEDIUM_CURVE; VERY_CURVED; }
enum XFLHatchedJiggle { NONE; BOUNCE; LOOSE; WILD; }
enum XFLHatchedLength {	EQUAL; SLIGHT_VARIATION; MEDIUM_VARIATION; RANDOM; }
enum XFLHatchedRotate { NONE; SLIGHT; MEDIUM; FREE; }
enum XFLStippleDotSize { TINY; SMALL; MEDIUM; LARGE; }
enum XFLStippleVariation { ONE_SIZE; SMALL_VARIATION; VARIED_SIZES; RANDOM_SIZES; }
enum XFLStippleDensity { VERY_DENSE; DENSE; SPARSE; VERY_SPARSE; }
enum XFLRaggedPattern { SOLID; SIMPLE; RANDOM; DOTTED; RANDOM_DOTTED; TRIPLE_DOTTED; RANDOM_TRIPLE_DOTTED; }
enum XFLRaggedWaveHeight { FLAT; WAVY; VERY_WAVY; WILD; }
enum XFLRaggedWaveLength { VERY_SHORT; SHORT; MEDIUM; LONG; }
// @formatter:on
enum XFLLineScaleMode {
	NONE;
	NORMAL;
	HORIZONTAL;
	VERTICAL;
}

enum XFLJointsStyle {
	MITER;
	ROUND;
	BEVEL;
}

enum XFLCapsStyle {
	NONE;
	ROUND;
	SQUARE;
}

enum XFLGradientType {
	LINEAR;
	RADIAL;
}

enum XFLSpreadMethod {
	PAD;
	REFLECT;
	REPEAT;
}

enum XFLInterpolationMethod {
	RGB;
	LINEAR_RGB;
}

enum XFLLayerType {
	NONE;
	FOLDER;
	MASK;
}

enum XFLBlendMode {
	NORMAL;
	LAYER;
	DARKEN;
	MULTIPLY;
	LIGHTEN;
	SCREEN;
	OVERLAY;
	HARDLIGHT;
	ADD;
	SUBTRACT;
	DIFFERENCE;
	INVERT;
	ALPHA;
	ERASE;
}

enum XFLTweenRotation {
	NONE;
	AUTO;
	CLOCKWISE;
	COUNTER_CLOCKWISE;
}

enum XFLEaseTarget {
	POSITION;
	SCALE;
	ROTATION;
	COLORS;
	FILTERS;
	ALL;
}

enum XFLEaseType {
	CLASSIC;
	CUSTOM;
	QUAD_IN;
	QUAD_OUT;
	QUAD_IN_OUT;
	CUBIC_IN;
	CUBIC_OUT;
	CUBIC_IN_OUT;
	QUART_IN;
	QUART_OUT;
	QUART_IN_OUT;
	QUINT_IN;
	QUINT_OUT;
	QUINT_IN_OUT;
	SINE_IN;
	SINE_OUT;
	SINE_IN_OUT;
	BACK_IN;
	BACK_OUT;
	BACK_IN_OUT;
	CIRC_IN;
	CIRC_OUT;
	CIRC_IN_OUT;
	BOUNCE_IN;
	BOUNCE_OUT;
	BOUNCE_IN_OUT;
	ELASTIC_IN;
	ELASTIC_OUT;
	ELASTIC_IN_OUT;
}

enum XFLAction {
	STOP;
	VISIBLE(visible:Bool);
}

enum XFLElementType {
	SHAPE;
	GROUP;
	SYMBOL;
	BITMAP;
	TEXT_FIELD;
}

enum XFLMediaType {
	SOUND;
	BITMAP;
}

enum XFLFillType {
	SOLID;
	GRADIENT;
	BITMAP;
}

enum XFLTweenType {
	SHAPE;
	MOTION;
	CLASSIC;
}

enum XFLPathWinding {
	EVEN_ODD;
	NON_ZERO;
}
