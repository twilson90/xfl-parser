package xfl.factory;

import haxe.ds.StringMap;
import openfl.display.Bitmap;
import openfl.display.BitmapData;
import openfl.display.BlendMode;
import openfl.display.CapsStyle;
import openfl.display.DisplayObject;
import openfl.display.FrameLabel;
import openfl.display.GradientType;
import openfl.display.InterpolationMethod;
import openfl.display.JointStyle;
import openfl.display.LineScaleMode;
import openfl.display.MovieClip;
import openfl.display.Scene;
import openfl.display.Shape;
import openfl.display.Graphics;
import openfl.display.SimpleButton;
import openfl.display.SpreadMethod;
import openfl.display.Sprite;
import openfl.display.Timeline;
import openfl.Lib;
// import openfl.display._internal.Proxy;
import openfl.display._internal.IBitmapDrawableType;
import openfl.filters.BevelFilter;
import openfl.filters.BitmapFilter;
import openfl.filters.BlurFilter;
import openfl.filters.DropShadowFilter;
import openfl.filters.GlowFilter;
import openfl.geom.ColorTransform;
import openfl.geom.Matrix;
import openfl.geom.Rectangle;
import openfl.geom.Point;
import openfl.text.TextField;
import openfl.text.TextFormat;
import haxe.io.Path;

using StringTools;

@:access(openfl.geom.ColorTransform)
@:access(openfl.display.DisplayObject)
@:access(openfl.text.Font)
@:access(openfl.geom.Matrix)
class OpenFlFactory {
	public var document:xfl.core.Document;
	public var excludeHiddenLayers:Bool = true;
	public var createHandlers:Array<(DisplayObject, IBitmapDrawableType) -> DisplayObject> = [];
	public var bitmapCache:StringMap<BitmapData> = new StringMap<BitmapData>();
	public var adjustFrameRate:Bool = false;

	static private var tempMatrix:Matrix = new Matrix();
	static private var tempColorTransform:ColorTransform = new ColorTransform();
	static private var tempRect:Rectangle = new Rectangle();
	static private var tempPoint:Point = new Point();
	static private var emptyFilterArray:Array<BitmapFilter> = [];
	static private var colorRegExPattern = ~/color/i;

	public function new(document:xfl.core.Document, ?settings:OpenFlFactorySettings) {
		this.document = document;
		if (settings == null)
			settings = {};
		if (settings.adjustFrameRate == true)
			adjustFrameRate = true;
	}

	public function createScene(name:String = null):MovieClip {
		var movieClip = new MovieClip();
		var xflTimeline = name == null ? document.timeline : document.getTimeline(name);
		var timeline = new Timeline2(this, xflTimeline);
		movieClip.attachTimeline(timeline);
		trace(movieClip.__children);
		return movieClip;
	}

	public function createButton(name:String):SimpleButton {
		var xflSymbol = document.getSymbol(name);
		var upState:DisplayObject = null;
		var overState:DisplayObject = null;
		var downState:DisplayObject = null;
		var hitTestState:DisplayObject = null;
		for (i in 0...xflSymbol.timeline.duration) {
			var frameSprite = new Sprite();
			var elements = xflSymbol.timeline.getElements(i);
			for (element in elements) {
				frameSprite.addChild(createDisplayObjectFromElement(element));
			}
			switch (i) {
				case 0:
					upState = frameSprite;
				case 1:
					overState = frameSprite;
				case 2:
					downState = frameSprite;
				case 3:
					hitTestState = frameSprite;
				default:
			}
		}
		var button = new SimpleButton(upState, overState, downState, hitTestState);
		return button;
	}

	public function createMovieClip(name:String):MovieClip {
		var movieClip = new MovieClip();
		var xflSymbol = document.getSymbol(name);
		var timeline = new Timeline2(this, xflSymbol.timeline);
		// timeline.speed = adjustFrameRate ? document.frameRate / Lib.current.stage.frameRate : 1;
		movieClip.attachTimeline(timeline);
		return movieClip;
	}

	public function createSprite(name:String):Sprite {
		var sprite = new Sprite();
		var xflSymbol = document.getSymbol(name);
		var timeline = new Timeline2(this, xflSymbol.timeline);
		timeline.initializeSprite(sprite);
		return sprite;
	}

	public function createGraphic(name:String, firstFrame:Int = 0, lastFrame:Int = -1, loop:xfl.core.Types.SymbolLoop = LOOP):MovieClip {
		var movieClip = new MovieClip();
		var xflSymbol = document.getSymbol(name);
		var timeline = new Timeline2(this, xflSymbol.timeline, firstFrame, lastFrame, loop);
		movieClip.attachTimeline(timeline);
		return movieClip;
	}

	public function createBitmap(name:String):Bitmap {
		var xflBitmap = document.getBitmap(name);
		var bitmap = new Bitmap(getBitmapData(xflBitmap));
		return bitmap;
	}

	public function createDisplayObjectFromElement(element:xfl.core.Element):DisplayObject {
		var curr:DisplayObject = null;
		switch (element._type) {
			case SYMBOL_INSTANCE:
				var symbolInstance:xfl.core.SymbolInstance = cast element;
				var symbol = symbolInstance.symbol;
				switch (symbolInstance.symbolType) {
					case MOVIE_CLIP:
						curr = createMovieClip(symbol.name);
					case GRAPHIC:
						curr = createGraphic(symbol.name, symbolInstance.firstFrame, symbolInstance.lastFrame, symbolInstance.loop);
					case BUTTON:
						curr = createButton(symbol.name);
				}
				if (symbol.scale9Grid != null) {
					curr.scale9Grid = xflRectToOpenFlRect(symbol.scale9Grid, tempRect);
				}
			case BITMAP_INSTANCE:
				var bitmapInstance:xfl.core.BitmapInstance = cast element;
				var bitmapData = getBitmapData(bitmapInstance.bitmap);
				var bitmap = new Bitmap(bitmapData);
				curr = bitmap;
			case GROUP:
				var group:xfl.core.Group = cast element;
				var sprite = new Sprite();
				for (elem in group.elements) {
					sprite.addChild(createDisplayObjectFromElement(elem));
				}
				curr = sprite;
			case SHAPE:
				var shapeElement:xfl.core.Shape = cast element;
				var shape = new Shape();

				for (i in 0...shapeElement.fillStyles.length) {
					var fillStyle = shapeElement.fillStyles[i];
					var fill = fillStyle.fill;
					switch (fill._type) {
						case SOLID:
							var solid:xfl.core.SolidFill = cast fill;
							shape.graphics.beginFill(Utils.hexStringToInt(solid.color), solid.alpha);
						case GRADIENT:
							var gradient:xfl.core.GradientFill = cast fill;
							var gradientType:GradientType = switch (gradient.gradientType) {
								case RADIAL: RADIAL;
								default: LINEAR;
							};
							var spreadMethod:SpreadMethod = switch (gradient.spreadMethod) {
								case REFLECT: REFLECT;
								case REPEAT: REPEAT;
								default: PAD;
							};
							var interpolationMethod:InterpolationMethod = switch (gradient.interpolationMethod) {
								case LINEAR_RGB: LINEAR_RGB;
								default: RGB;
							};
							var matrix = xflMatrixToOpenFlMatrix(gradient.matrix, tempMatrix);
							var colors = gradient.entries.map((e) -> Utils.hexStringToInt(e.color));
							var alphas = gradient.entries.map((e) -> e.alpha);
							var ratios = gradient.entries.map((e) -> Std.int(e.ratio * 255));
							shape.graphics.beginGradientFill(gradientType, colors, alphas, ratios, matrix, spreadMethod, interpolationMethod);
						case BITMAP:
							var bitmap:xfl.core.BitmapFill = cast fill;
							var bitmapData = getBitmapData(document.getBitmap(bitmap.bitmapPath));
							var matrix = xflMatrixToOpenFlMatrix(bitmap.matrix, tempMatrix);
							shape.graphics.beginBitmapFill(bitmapData, matrix, true, false);
						default:
					}
					var contours = shapeElement.graph.getFillContours(i);
					for (contour in contours) {
						drawContour(shape.graphics, contour);
					}
					shape.graphics.endFill();
				}

				for (i in 0...shapeElement.strokeStyles.length) {
					var strokeStyle = shapeElement.strokeStyles[i];
					var fillStyle = strokeStyle.fillStyle;
					var fill = fillStyle.fill;
					var scaleMode:LineScaleMode = switch (strokeStyle.scaleMode) {
						case NONE: NONE;
						case NORMAL: NORMAL;
						case HORIZONTAL: HORIZONTAL;
						case VERTICAL: VERTICAL;
					};
					var caps:CapsStyle = switch (strokeStyle.caps) {
						case NONE: NONE;
						case ROUND: ROUND;
						case SQUARE: SQUARE;
					};
					var joints:JointStyle = switch (strokeStyle.joints) {
						case MITER: MITER;
						case ROUND: ROUND;
						case BEVEL: BEVEL;
					};

					switch (fill._type) {
						case SOLID:
							var solidFill:xfl.core.SolidFill = cast fill;
							shape.graphics.lineStyle(strokeStyle.weight, Utils.hexStringToInt(solidFill.color), solidFill.alpha, true, scaleMode, caps,
								joints, strokeStyle.miterLimit);
						case GRADIENT:
							var gradientFill:xfl.core.GradientFill = cast fill;
							shape.graphics.lineStyle(strokeStyle.weight, 0, 1, true, scaleMode, caps, joints, strokeStyle.miterLimit);
							var gradientType:GradientType = switch (gradientFill.gradientType) {
								case LINEAR: LINEAR;
								case RADIAL: RADIAL;
							};
							var spreadMethod:SpreadMethod = switch (gradientFill.spreadMethod) {
								case PAD: PAD;
								case REFLECT: REFLECT;
								case REPEAT: REPEAT;
							};
							var interpolationMethod:InterpolationMethod = switch (gradientFill.interpolationMethod) {
								case LINEAR_RGB: LINEAR_RGB;
								case RGB: RGB;
							};
							var colors = gradientFill.entries.map((e) -> Utils.hexStringToInt(e.color));
							var alphas = gradientFill.entries.map((e) -> e.alpha);
							var ratios = gradientFill.entries.map((e) -> Std.int(e.ratio * 255));
							var matrix = xflMatrixToOpenFlMatrix(gradientFill.matrix, new Matrix());
							shape.graphics.lineGradientStyle(gradientType, colors, alphas, ratios, matrix, spreadMethod, interpolationMethod);
						case BITMAP:
							var bitmapFill:xfl.core.BitmapFill = cast fill;
							var bitmapData = getBitmapData(document.getBitmap(bitmapFill.bitmapPath));
							var matrix = xflMatrixToOpenFlMatrix(bitmapFill.matrix, new Matrix());
							shape.graphics.lineStyle(strokeStyle.weight, 0, 1, true, scaleMode, caps, joints, strokeStyle.miterLimit);
							shape.graphics.lineBitmapStyle(bitmapData, matrix, true, true);
						default:
					}
					for (edge in shapeElement.edges) {
						if (edge.strokeStyle == i) {
							drawContour(shape.graphics, edge.edges);
						}
					}
				}
				shape.graphics.lineStyle();
				curr = shape;
			case TEXT_FIELD:
				var xflTextField:xfl.core.TextField = cast element;
				var textField = new TextField();
				var textFormat = null;
				textField.width = xflTextField.width;
				textField.height = xflTextField.height;
				textField.text = xflTextField.text;
				for (xflTextFormat in xflTextField.textFormats) {
					textFormat = new TextFormat();
					// var font = Font.getFont(xflTextFormat.font);
					// if (font != null) {
					// 	var openFlFont:openfl.text.Font = null;
					// 	openFlFont = openfl.text.Font.__fontByName.get(font.familyName);
					// 	if (openFlFont == null) {
					// 		openFlFont = openfl.text.Font.fromFile(font.path);
					// 		openfl.text.Font.registerFont(openFlFont);
					// 	}
					// 	if (openFlFont != null) {
					// 		textFormat.font = openFlFont.fontName;
					// 	}
					// }
					textFormat.font = xflTextFormat.font;
					textFormat.align = switch (xflTextFormat.alignment) {
						case LEFT: LEFT;
						case RIGHT: RIGHT;
						case CENTER: CENTER;
					};
					textFormat.kerning = xflTextFormat.kerning;
					textFormat.rightMargin = Std.int(xflTextFormat.rightMargin);
					textFormat.leftMargin = Std.int(xflTextFormat.leftMargin);
					textFormat.letterSpacing = xflTextFormat.letterSpacing;
					textFormat.color = Utils.hexStringToInt(xflTextFormat.color);
					textFormat.indent = Std.int(xflTextFormat.indent);
					textField.setTextFormat(textFormat, xflTextFormat.beginIndex, xflTextFormat.endIndex);
				}
				if (textFormat != null)
					textField.defaultTextFormat = textFormat;

				switch (xflTextField.textFieldType) {
					case STATIC:
						textField.selectable = false;
					case INPUT:
						textField.type = INPUT;
					case DYNAMIC:
				}
				curr = textField;

			default:
				trace("Unsupported element type: " + element._type);
				curr = new DisplayObject();
		}

		for (handler in createHandlers) {
			curr = handler(curr, curr.__drawableType);
		}

		if (curr != null) {
			applyElementAttributes(curr, element);
		}
		return curr;
	}

	private function drawContour(graphics:Graphics, edges:Array<xfl.core.Types.EdgeType>) {
		var position = OpenFlFactory.tempPoint;
		position.setTo(0, 0);
		for (edge in edges) {
			switch (edge) {
				case LINE(x0, y0, x1, y1):
					if (position.x != x0 || position.y != y0)
						graphics.moveTo(x0, y0);
					graphics.lineTo(x1, y1);
					position.setTo(x1, y1);
				case CURVE(x0, y0, x1, y1, x2, y2):
					if (position.x != x0 || position.y != y0)
						graphics.moveTo(x0, y0);
					graphics.curveTo(x1, y1, x2, y2);
					position.setTo(x2, y2);
			}
		}
	}

	public function applyElementAttributes(curr:DisplayObject, element:xfl.core.Element) {
		curr.transform.matrix = xflMatrixToOpenFlMatrix(element.matrix, tempMatrix);
		curr.transform.colorTransform = xflColorTransformToOpenFlColorTransform(element.colorTransform, tempColorTransform);
		if (element.filters.length == 0) {
			curr.filters = emptyFilterArray;
		} else {
			var filters = [];
			for (xflFilter in element.filters) {
				var filter = xflFilterToOpenFlFilter(xflFilter);
				if (filter != null) {
					filters.push(filter);
				}
			}
			curr.filters = filters;
		}

		if (element._type == SYMBOL_INSTANCE) {
			var instance:xfl.core.SymbolInstance = cast element;
			if (instance.name != null) {
				curr.name = instance.name;
			}
			curr.visible = instance.visible;
			curr.blendMode = xflBlendModeToOpenFlBlendMode(instance.blendMode);
			curr.cacheAsBitmap = instance.cacheAsBitmap || instance.exportAsBitmap;
			#if (openfl >= "9.5.0")
			if (instance.metaData != null) {
				curr.metaData = mapToObject(instance.metaData);
			}
			#end

			#if openfljs
			Reflect.setField(sprite, displayObject.name, displayObject);
			#end
		}
	}

	private function getBitmapData(bitmap:xfl.core.Bitmap):BitmapData {
		if (!bitmapCache.exists(bitmap.name)) {
			var bitmapData:BitmapData = null;
			bitmapData = BitmapData.fromBytes(bitmap.data);
			bitmapCache.set(bitmap.name, bitmapData);
		}
		return bitmapCache.get(bitmap.name);
	}

	public static function xflMatrixToOpenFlMatrix(matrix:xfl.core.Matrix, m:Matrix):Matrix {
		m.a = matrix.a;
		m.b = matrix.b;
		m.c = matrix.c;
		m.d = matrix.d;
		m.tx = matrix.tx;
		m.ty = matrix.ty;
		return m;
	}

	public static function xflColorTransformToOpenFlColorTransform(colorTransform:xfl.core.ColorTransform, c:ColorTransform):ColorTransform {
		c.redMultiplier = colorTransform.redMultiplier;
		c.greenMultiplier = colorTransform.greenMultiplier;
		c.blueMultiplier = colorTransform.blueMultiplier;
		c.alphaMultiplier = colorTransform.alphaMultiplier;
		c.redOffset = colorTransform.redOffset;
		c.greenOffset = colorTransform.greenOffset;
		c.blueOffset = colorTransform.blueOffset;
		c.alphaOffset = colorTransform.alphaOffset;
		return c;
	}

	public static function xflRectToOpenFlRect(rect:xfl.core.Rectangle, out:Rectangle):Rectangle {
		out.setTo(rect.x, rect.y, rect.width, rect.height);
		return out;
	}

	public static function xflBlendModeToOpenFlBlendMode(blendMode:xfl.core.Types.BlendMode):BlendMode {
		switch (blendMode) {
			case NORMAL:
				return NORMAL;
			case LAYER:
				return LAYER;
			case DARKEN:
				return DARKEN;
			case MULTIPLY:
				return MULTIPLY;
			case LIGHTEN:
				return LIGHTEN;
			case SCREEN:
				return SCREEN;
			case OVERLAY:
				return OVERLAY;
			case HARDLIGHT:
				return HARDLIGHT;
			case ADD:
				return ADD;
			case SUBTRACT:
				return SUBTRACT;
			case DIFFERENCE:
				return DIFFERENCE;
			case INVERT:
				return INVERT;
			case ALPHA:
				return ALPHA;
			case ERASE:
				return ERASE;
		}
		return null;
	}

	public static function getFilterClass(filterType:xfl.core.Types.FilterType):Class<BitmapFilter> {
		switch (filterType) {
			case BLUR:
				return BlurFilter;
			case DROP_SHADOW:
				return DropShadowFilter;
			case GLOW:
				return GlowFilter;
			case BEVEL:
				return BevelFilter;
			case GRADIENT_GLOW, GRADIENT_BEVEL, ADJUST_COLOR:
				return null;
			default:
				return null;
		}
	}

	public static function createFilter(filterType:xfl.core.Types.FilterType):BitmapFilter {
		switch (filterType) {
			case BLUR:
				return new BlurFilter();
			case DROP_SHADOW:
				return new DropShadowFilter();
			case GLOW:
				return new GlowFilter();
			case BEVEL:
				return new BevelFilter();
			case GRADIENT_GLOW, GRADIENT_BEVEL, ADJUST_COLOR:
				return null;
			default:
				return null;
		}
	}

	public static function xflFilterToOpenFlFilter(xflFilter:xfl.core.Filter, filter:BitmapFilter = null):BitmapFilter {
		filter = createFilter(xflFilter._type);
		if (filter != null) {
			for (key in xflFilter.params.keys()) {
				var value = xflFilter.params.get(key);
				if (colorRegExPattern.match(key)) {
					value = Utils.hexStringToInt(value);
				}
				Reflect.setProperty(filter, key, value);
			}
		}
		return filter;
	}

	public static function mapToObject(map:Map<String, Dynamic>):Dynamic {
		var obj:Dynamic = {};
		for (k in map.keys()) {
			Reflect.setField(obj, k, map.get(k));
		}
		return obj;
	}
}

@:access(openfl.display.DisplayObject)
@:access(openfl.display.MovieClip)
@:access(openfl.geom.ColorTransform)
@:access(openfl.geom.Matrix)
@:access(xfl.factory.OpenFlFactory)
class Timeline2 extends Timeline {
	var factory:OpenFlFactory;
	var timeline:xfl.core.Timeline;
	var startFrame:Int;
	var endFrame:Int;
	var loop:xfl.core.Types.SymbolLoop;
	var sprite:Sprite;
	var isMovieClip:Bool;
	var instanceFields:Array<String>;
	var previousFrameIndex:Int = -1;
	var frameDisplayObjects:Array<FrameDisplayObject> = [];
	var layers:Array<xfl.core.Layer>;

	static private var tempMatrix:Matrix = new Matrix();
	static private var tempColorTransform:ColorTransform = new ColorTransform();

	static private var tempXFLTransformComponents1:xfl.core.TransformComponents = new xfl.core.TransformComponents();
	static private var tempXFLTransformComponents2:xfl.core.TransformComponents = new xfl.core.TransformComponents();
	static private var tempXFLMatrix1:xfl.core.Matrix = new xfl.core.Matrix();
	static private var tempXFLMatrix2:xfl.core.Matrix = new xfl.core.Matrix();
	static private var tempXFLPoint:xfl.core.Point = new xfl.core.Point();

	public function new(factory:OpenFlFactory, timeline:xfl.core.Timeline, startFrame:Int = 0, endFrame:Int = -1, loop:xfl.core.Types.SymbolLoop = LOOP) {
		super();

		if (factory.adjustFrameRate) {
			// this.frameRate = factory.document.frameRate;
		}

		this.factory = factory;
		this.timeline = timeline;

		if (endFrame == -1) {
			endFrame = timeline.duration - 1;
		}
		this.startFrame = startFrame;
		this.endFrame = endFrame;
		this.loop = loop;

		var filtered = [];
		for (layer in timeline.layers) {
			if (factory.excludeHiddenLayers && !layer.visible)
				continue;
			filtered.push(layer);
		}
		this.layers = filtered;

		var labels:Array<FrameLabel> = [];
		for (layer in layers) {
			for (frame in layer.frames) {
				if (frame.name != null) {
					labels.push(new FrameLabel(frame.name, frame.index));
				}
			}
		}
		labels.sort(sortLabelsByFrame);

		var numFrames = endFrame - startFrame + 1;
		scenes = [new Scene("", labels, numFrames)];
	}

	private function sortObjectsByDepth(a:FrameDisplayObject, b:FrameDisplayObject):Int {
		return b.depth - a.depth;
	}

	private function sortLabelsByFrame(a:FrameLabel, b:FrameLabel):Int {
		return a.frame - b.frame;
	}

	public override function enterFrame(currentFrameIndex1:Int):Void {
		if (previousFrameIndex == currentFrameIndex1)
			return;

		previousFrameIndex = currentFrameIndex1;

		var depth = 0;
		var containerDirty:Bool = false;
		var f = resolveFrameIndex(currentFrameIndex1 - 1);

		for (layer in layers) {
			var frame = layer.getFrameAt(f);
			if (frame == null)
				continue;

			var firstSymbol:FrameDisplayObject = null;
			for (e in frame.elements) {
				var o = getFrameDisplayObject(e);
				if (o == null) {
					o = new FrameDisplayObject(factory.createDisplayObjectFromElement(e), e);
					// sprite.addChild(o.displayObject);
					frameDisplayObjects.push(o);
				}
				if (o.lastFrame != frame) {
					factory.applyElementAttributes(o.displayObject, e);
				}
				if (o.symbol != null && firstSymbol == null) {
					firstSymbol = o;
				}
				if (o.depth != depth) {
					o.depth = depth;
					containerDirty = true;
				}
				var mask:DisplayObject = null;
				var parentLayer = frame.layer.parentLayer;
				if (parentLayer != null && parentLayer.layerType == MASK) {
					var maskFrame = parentLayer.getFrameAt(f);
					for (e in maskFrame.elements) {
						if (e._type == SHAPE) {
							var maskObject = getFrameDisplayObject(e, false);
							mask = maskObject.displayObject;
							break;
						}
					}
				}
				#if (openfl >= "9.5.0")
				o.displayObject.clippingLayer = mask;
				#else
				o.displayObject.mask = mask;
				#end

				o.lastFrame = frame;
				o.used = true;
				o.element = e;
				depth++;
			}

			if (frame.tween != null && firstSymbol != null) {
				var tween = frame.tween;
				if (tween.tweenType == CLASSIC) {
					// todo: element.origin
					var target = firstSymbol.displayObject;
					var nextFrame = frame.next;
					if (nextFrame != null) {
						var t = (f - frame.index) / frame.duration;
						var e1 = frame.firstSymbolInstance;
						var e2 = nextFrame.firstSymbolInstance;
						if (e1 != null && e2 != null && e1.symbol == e2.symbol) {
							if (e1.matrix != null || e2.matrix != null || !target.transform.matrix.equals(Matrix.__identity)) {
								var tPosition = tween.evaluateEase(POSITION, t);
								var tRotation = tween.evaluateEase(ROTATION, t);
								var tScale = tween.evaluateEase(SCALE, t);
								target.transform.matrix = lerpTransform(e1.matrix, e2.matrix, e1.origin, e2.origin, tPosition, tRotation, tScale,
									tween.rotation, tween.numRotations, tempMatrix);
							}
							if (e1.colorTransform != null
								|| e2.colorTransform != null
								|| !target.transform.colorTransform.__isDefault(false)) {
								var tColors = tween.evaluateEase(COLORS, t);
								target.transform.colorTransform = lerpColorTransform(e1.colorTransform, e2.colorTransform, tColors, tempColorTransform);
							}
							if (e1.filters != null || e2.filters != null || target.__filters != null) {
								var tFilters = tween.evaluateEase(FILTERS, t);
								target.filters = lerpFilters(e1.filters, e2.filters, tFilters, target.__filters);
							}
						}
					}
				}
			}
		}

		var i = 0;
		while (i < frameDisplayObjects.length) {
			var o = frameDisplayObjects[i];
			if (!o.used) {
				frameDisplayObjects.splice(i, 1);
				if (o.displayObject.parent == sprite) {
					sprite.removeChild(o.displayObject);
				}
				continue;
			}
			o.used = false;
			i++;
		}

		if (containerDirty) {
			frameDisplayObjects.sort(sortObjectsByDepth);
			var i = 0;
			for (o in frameDisplayObjects) {
				sprite.addChildAt(o.displayObject, i);
				i++;
			}
		}
	}

	private function getFrameDisplayObject(e:xfl.core.Element, skipUsed:Bool = true):FrameDisplayObject {
		var o:FrameDisplayObject = null;
		for (o2 in frameDisplayObjects) {
			if (skipUsed && o2.used)
				continue;
			if (o2.element == e) {
				o = o2;
				break;
			}
		}
		// find symbol with same instance and re-use it. What about frame?
		if (o == null && e._type == SYMBOL_INSTANCE) {
			var symbol = cast(e, xfl.core.SymbolInstance).symbol;
			for (o2 in frameDisplayObjects) {
				if (skipUsed && o2.used)
					continue;
				if (o2.symbol == symbol && o2.lastFrame.layer == e.frame.layer) {
					o = o2;
					break;
				}
			}
		}

		return o;
	}

	private function init(sprite:Sprite):Void {
		if (this.sprite == sprite)
			return;

		this.sprite = sprite;

		#if !openfljs
		instanceFields = Type.getInstanceFields(Type.getClass(sprite));
		#end

		enterFrame(1);
	}

	public override function initializeSprite(sprite:Sprite):Void {
		this.isMovieClip = false;
		init(sprite);
	}

	public override function attachMovieClip(movieClip:MovieClip):Void {
		this.isMovieClip = true;
		init(movieClip);
	}

	@:noCompletion private function __updateInstanceFields():Void {
		for (field in instanceFields) {
			var length = sprite.numChildren;
			for (i in 0...length) {
				var child = sprite.getChildAt(i);
				if (child.name == field) {
					Reflect.setField(sprite, field, child);
					break;
				}
			}
		}
	}

	#if hscript
	@:noCompletion private function __createScriptCallback(parser:Parser, scriptSource:String):MovieClip->Void {
		var program = parser.parseString(scriptSource);
		var interp = new Interp();

		return function(scope:MovieClip):Void {
			interp.variables.set("this", scope);
			interp.execute(program);
		};
	}
	#end

	#if js
	@:noCompletion private function __createScriptCallback(scriptSource:String):MovieClip->Void {
		var script = untyped untyped #if haxe4 js.Syntax.code #else __js__ #end ("eval({0})", "(function(){" + scriptSource + "})");
		return function(scope:MovieClip):Void {
			try {
				script.call(scope);
			} catch (e:Dynamic) {
				Log.info("Error evaluating frame script\n "
					+ e
					+ "\n"
					+ haxe.CallStack.exceptionStack().map(function(a) {
						return untyped a[2];
					}).join("\n")
					+ "\n"
					+ e.stack
					+ "\n"
					+ untyped script.toString());
			}
		};
	}
	#end

	public static inline function lerp(a:Float, b:Float, t:Float):Float {
		return a + (b - a) * t;
	}

	public static function lerpTransform(m1:xfl.core.Matrix, m2:xfl.core.Matrix, origin1:xfl.core.Point, origin2:xfl.core.Point, tPosition:Float,
			tRotation:Float, tScale:Float, rotation:xfl.core.Types.TweenRotation, numRotations:Int, target:Matrix):Matrix {
		if (m1 == null)
			m1 = xfl.core.Matrix.empty;
		if (m2 == null)
			m2 = xfl.core.Matrix.empty;

		var nm1 = tempXFLMatrix1.copyFrom(m1);
		var nm2 = tempXFLMatrix2.copyFrom(m2);
		nm1.applyOrigin(-origin1.x, -origin1.y);
		nm2.applyOrigin(-origin2.x, -origin2.y);
		var t1 = tempXFLTransformComponents1.fromMatrix(nm1);
		var t2 = tempXFLTransformComponents2.fromMatrix(nm2);

		var x = lerp(t1.x, t2.x, tPosition);
		var y = lerp(t1.y, t2.y, tPosition);
		var rotation = lerpRotation(t1.rotation, t2.rotation, tRotation, rotation, numRotations);
		var scaleX = lerp(t1.scaleX, t2.scaleX, tScale);
		var scaleY = lerp(t1.scaleY, t2.scaleY, tScale);
		var skew = lerp(t1.skew, t2.skew, tScale);

		var m = tempXFLMatrix1.fromComponents(x, y, rotation, scaleX, scaleY, skew);

		// this is not how Flash works, if transformationPoint changes it makes a mess of it.
		// However if we lerp it we get a better result, but not Flash accurate.
		var ox = lerp(origin1.x, origin2.x, tPosition);
		var oy = lerp(origin1.y, origin2.y, tPosition);
		m.applyOrigin(ox, oy);
		// more accurate to Flash:
		// m.applyOrigin(origin1.x, origin2.x);
		target.setTo(m.a, m.b, m.c, m.d, m.tx, m.ty);

		return target;
	}

	static inline function lerpRotation(start:Float, end:Float, t:Float, dir:xfl.core.Types.TweenRotation, numRotations:Int):Float {
		if (dir == NONE)
			return start;

		var TWO_PI = Math.PI * 2;
		var delta = end - start;
		var rotation = 0.0;

		switch (dir) {
			case AUTO:
				var shortest = ((delta + Math.PI) % TWO_PI) - Math.PI;
				rotation = start + shortest * t;

			case CLOCKWISE:
				if (delta < 0)
					delta += TWO_PI;
				rotation = start + (delta + numRotations * TWO_PI) * t;

			case COUNTER_CLOCKWISE:
				if (delta > 0)
					delta -= TWO_PI;
				rotation = start + (delta - numRotations * TWO_PI) * t;

			default:
		}

		return rotation % TWO_PI;
	}

	public static function lerpColorTransform(c1:xfl.core.ColorTransform, c2:xfl.core.ColorTransform, t:Float, target:ColorTransform):ColorTransform {
		if (c1 == null)
			c1 = xfl.core.ColorTransform.empty;
		if (c2 == null)
			c2 = xfl.core.ColorTransform.empty;

		var ro = lerp(c1.redOffset, c2.redOffset, t);
		var go = lerp(c1.greenOffset, c2.greenOffset, t);
		var bo = lerp(c1.blueOffset, c2.blueOffset, t);
		var ao = lerp(c1.alphaOffset, c2.alphaOffset, t);
		var rm = lerp(c1.redMultiplier, c2.redMultiplier, t);
		var gm = lerp(c1.greenMultiplier, c2.greenMultiplier, t);
		var bm = lerp(c1.blueMultiplier, c2.blueMultiplier, t);
		var am = lerp(c1.alphaMultiplier, c2.alphaMultiplier, t);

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

	public static function lerpFilters(f1:Array<xfl.core.Filter>, f2:Array<xfl.core.Filter>, t:Float, target:Array<BitmapFilter>):Array<BitmapFilter> {
		var newFilters:Array<BitmapFilter> = [];
		var used = new Map<xfl.core.Filter, Bool>();

		if (f1 == null)
			f1 = [];
		if (f2 == null)
			f2 = [];

		for (a in f1) {
			var params1 = a.params;
			var params2:Map<String, Dynamic> = null;
			for (f in f2) {
				if (f._type != a._type || used.exists(f))
					continue;

				used.set(f, true);
				params2 = f.params;
				break;
			}
			newFilters.push(lerpFilter(params1, params2, t, a._type, target));
		}

		// remaining
		for (b in f2) {
			if (used.exists(b))
				continue;

			newFilters.push(lerpFilter(null, b.params, t, b._type, target));
		}
		return newFilters;
	}

	public static function lerpFilter(params1:Map<String, Dynamic>, params2:Map<String, Dynamic>, t:Float, filterType:xfl.core.Types.FilterType,
			oldFilters:Array<BitmapFilter>):BitmapFilter {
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
		var filterClass:Class<BitmapFilter> = OpenFlFactory.getFilterClass(filterType);
		if (filterClass == null)
			return null;

		var filter:BitmapFilter = null;
		for (oldFilter in oldFilters) {
			if (Type.getClass(oldFilter) == filterClass) {
				filter = oldFilter;
				break;
			}
		}
		if (filter == null)
			filter = OpenFlFactory.createFilter(filterType);

		for (key in allParams.keys()) {
			var value1:Dynamic = params1 != null ? params1.get(key) : null;
			var value2:Dynamic = params2 != null ? params2.get(key) : null;
			if (value1 == null && value2 == null)
				throw "Filter parameter " + key + " is not set in both filters";
			if (value1 == null)
				value1 = getDefaultFilterValue(key, value2);
			if (value2 == null)
				value2 = getDefaultFilterValue(key, value1);

			var lerpValue = lerp(value1, value2, t);
			Reflect.setProperty(filter, key, lerpValue);
		}

		return filter;
	}

	public static function getDefaultFilterValue(key:String, defaultValue:Dynamic):Dynamic {
		switch (key) {
			case "blurX", "blurY", "strength", "distance":
				return 0;
			default:
				return defaultValue;
		}
	}

	public function resolveFrameIndex(playheadIndex:Int):Int {
		var length = endFrame - startFrame + 1;
		if (length <= 0)
			return startFrame;

		switch (loop) {
			case LOOP:
				var i = playheadIndex % length;
				if (i < 0)
					i += length;
				return startFrame + i;

			case LOOP_REVERSE:
				var i = playheadIndex % length;
				if (i < 0)
					i += length;
				return endFrame - i;

			case PLAY_ONCE:
				var i = playheadIndex;
				if (i < 0)
					i = 0;
				if (i >= length)
					i = length - 1;
				return startFrame + i;

			case PLAY_ONCE_REVERSE:
				var i = playheadIndex;
				if (i < 0)
					i = 0;
				if (i >= length)
					i = length - 1;
				return endFrame - i;

			case SINGLE_FRAME:
				return startFrame;
		}
	}
}

class FrameDisplayObject {
	public var displayObject:DisplayObject;
	public var symbol:xfl.core.Symbol;
	public var lastFrame:xfl.core.Frame;
	public var element:xfl.core.Element;
	public var used:Bool = false;
	public var depth:Int = -1;

	public function new(displayObject:DisplayObject, element:xfl.core.Element) {
		this.displayObject = displayObject;
		this.element = element;
		if (element._type == SYMBOL_INSTANCE)
			this.symbol = cast(element, xfl.core.SymbolInstance).symbol;
	}
}

// class FrameLayerMask {
// 	public var layerMask:xfl.core.Layer;
// 	public var movieClip:MovieClip;
// 	public function new(mc:MovieClip, layerMask:xfl.core.Layer) {
// 		this.movieClip = mc;
// 		this.layerMask = layerMask;
// 	}
// }

typedef OpenFlFactorySettings = {
	?adjustFrameRate:Bool
}
