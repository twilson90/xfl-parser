package xfl.factory;

import haxe.ds.StringMap;
import openfl.Lib;
import openfl.display.Bitmap;
import openfl.display.BitmapData;
import openfl.display.CapsStyle;
import openfl.display.DisplayObject;
import openfl.display.FrameLabel;
import openfl.display.GradientType;
import openfl.display.Graphics;
import openfl.display.InterpolationMethod;
import openfl.display.JointStyle;
import openfl.display.LineScaleMode;
import openfl.display.MovieClip;
import openfl.display.Scene;
import openfl.display.Shape;
import openfl.display.SimpleButton;
import openfl.display.SpreadMethod;
import openfl.display.Sprite;
import openfl.display._internal.Context3DGraphics;
import openfl.display._internal.IBitmapDrawableType;
import openfl.filters.BevelFilter;
import openfl.filters.BitmapFilter;
import openfl.filters.BlurFilter;
import openfl.filters.DropShadowFilter;
import openfl.filters.GlowFilter;
import openfl.geom.ColorTransform;
import openfl.geom.Matrix;
import openfl.geom.Point;
import openfl.geom.Rectangle;
import openfl.text.TextField;
import openfl.text.TextFormat;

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

	private var shapeCache:Map<xfl.core.Shape, Graphics> = new Map<xfl.core.Shape, Graphics>();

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

	public function bundle() {
		var bundler = new Bundler(this);
		bundler.bundle();
	}

	public function createScene(name:String = null):MovieClip2 {
		var movieClip = new MovieClip2();
		var xflTimeline = name == null ? document.timeline : document.getTimeline(name);
		var timeline = new Timeline2(this, xflTimeline);
		movieClip.attachTimeline(timeline);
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

	public function createMovieClip(name:String):MovieClip2 {
		var movieClip = new MovieClip2();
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

	public function createGraphic(name:String, firstFrame:Int = 0, lastFrame:Int = -1, loop:xfl.core.Types.SymbolLoop = LOOP) {
		var movieClip = new MovieClip2();
		var xflSymbol = document.getSymbol(name);
		var timeline = new Timeline2(this, xflSymbol.timeline);
		if (loop == SINGLE_FRAME) {
			lastFrame = firstFrame;
		}
		timeline.startFrame = firstFrame;
		timeline.endFrame = lastFrame;
		timeline.loopMode = switch (loop) {
			case LOOP: LOOP;
			case LOOP_REVERSE: LOOP_REVERSE;
			case PLAY_ONCE: PLAY_ONCE;
			case PLAY_ONCE_REVERSE: PLAY_ONCE_REVERSE;
			default: LOOP;
		};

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
				var xflSymbolInstance:xfl.core.SymbolInstance = cast element;
				var xflSymbol = xflSymbolInstance.symbol;
				switch (xflSymbolInstance.symbolType) {
					case MOVIE_CLIP:
						curr = createMovieClip(xflSymbol.name);
					case GRAPHIC:
						curr = createGraphic(xflSymbol.name, xflSymbolInstance.firstFrame, xflSymbolInstance.lastFrame, xflSymbolInstance.loop);
					case BUTTON:
						curr = createButton(xflSymbol.name);
				}
				if (xflSymbol.scale9Grid != null) {
					curr.scale9Grid = xflRectToOpenFlRect(xflSymbol.scale9Grid, tempRect);
				}
			case BITMAP_INSTANCE:
				var xflBitmapInstance:xfl.core.BitmapInstance = cast element;
				var bitmapData = getBitmapData(xflBitmapInstance.bitmap);
				var bitmap = new Bitmap(bitmapData);
				curr = bitmap;
			case GROUP:
				var xflGroup:xfl.core.Group = cast element;
				var sprite = new Group();
				for (e in xflGroup.elements) {
					sprite.addChild(createDisplayObjectFromElement(e));
				}
				curr = sprite;
			case SHAPE:
				var shapeElement:xfl.core.Shape = cast element;
				var shape = new Shape();
				var g = shape.graphics;

				for (i in 0...shapeElement.fillStyles.length) {
					var fillStyle = shapeElement.fillStyles[i];
					var fill = fillStyle.fill;
					switch (fill._type) {
						case SOLID:
							var solid:xfl.core.SolidFill = cast fill;
							g.beginFill(Utils.hexStringToInt(solid.color), solid.alpha);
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
							g.beginGradientFill(gradientType, colors, alphas, ratios, matrix, spreadMethod, interpolationMethod);
						case BITMAP:
							var bitmap:xfl.core.BitmapFill = cast fill;
							var bitmapData = getBitmapData(document.getBitmap(bitmap.bitmapPath));
							var matrix = xflMatrixToOpenFlMatrix(bitmap.matrix, tempMatrix);
							g.beginBitmapFill(bitmapData, matrix, true, false);
						default:
					}
					var contours = shapeElement.graph.getFillContours(i);
					for (contour in contours) {
						drawContour(g, contour);
					}
					g.endFill();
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

					g.moveTo(0, 0);
					switch (fill._type) {
						case SOLID:
							var solidFill:xfl.core.SolidFill = cast fill;
							g.lineStyle(strokeStyle.weight, Utils.hexStringToInt(solidFill.color), solidFill.alpha, true, scaleMode, caps, joints,
								strokeStyle.miterLimit);
						case GRADIENT:
							var gradientFill:xfl.core.GradientFill = cast fill;
							g.lineStyle(strokeStyle.weight, 0, 1, true, scaleMode, caps, joints, strokeStyle.miterLimit);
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
							g.lineGradientStyle(gradientType, colors, alphas, ratios, matrix, spreadMethod, interpolationMethod);
						case BITMAP:
							var bitmapFill:xfl.core.BitmapFill = cast fill;
							var bitmapData = getBitmapData(document.getBitmap(bitmapFill.bitmapPath));
							var matrix = xflMatrixToOpenFlMatrix(bitmapFill.matrix, new Matrix());
							g.lineStyle(strokeStyle.weight, 0, 1, true, scaleMode, caps, joints, strokeStyle.miterLimit);
							g.lineBitmapStyle(bitmapData, matrix, true, true);
						default:
					}
					for (edge in shapeElement.edges) {
						if (edge.strokeStyle == i) {
							drawContour(g, edge.edges);
						}
					}
					g.lineStyle();
				}
				// shape.graphics = shapeCache.get(shapeElement);
				curr = shape;
			// case MORPH_SHAPE:
			// 	var morphShapeElement:xfl.core.Shape.MorphShape = cast element;
			// 	var morphShape = new MorphShape();
			// 	morphShape.shapes = [
			// 		for (shape in morphShapeElement.shapes)
			// 			cast(createDisplayObjectFromElement(shape), Shape)
			// 	];
			// 	curr = morphShape;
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

	private function drawContour(graphics:Graphics, edges:Array<xfl.core.Types.Segment>) {
		var position = OpenFlFactory.tempPoint;
		position.setTo(0, 0);
		for (e in edges) {
			switch (e) {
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
		setTransform(curr, element.matrix);
		setColorTransform(curr, element.colorTransform);
		setFilters(curr, element.filters);

		if (element._type == SYMBOL_INSTANCE) {
			var instance:xfl.core.SymbolInstance = cast element;
			if (instance.name != null) {
				curr.name = instance.name;
			}
			curr.visible = instance.visible;
			curr.blendMode = switch (instance.blendMode) {
				case NORMAL: NORMAL;
				case LAYER: LAYER;
				case DARKEN: DARKEN;
				case MULTIPLY: MULTIPLY;
				case LIGHTEN: LIGHTEN;
				case SCREEN: SCREEN;
				case OVERLAY: OVERLAY;
				case HARDLIGHT: HARDLIGHT;
				case ADD: ADD;
				case SUBTRACT: SUBTRACT;
				case DIFFERENCE: DIFFERENCE;
				case INVERT: INVERT;
				case ALPHA: ALPHA;
				case ERASE: ERASE;
			}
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

	public static function xflPointToOpenFlPoint(point:xfl.core.Point, p:Point):Point {
		p.x = point.x;
		p.y = point.y;
		return p;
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
				// TODO: implement all filters
				trace("filter not implemented: " + Type.enumConstructor(filterType));
				return null;
			default:
				return null;
		}
	}

	public static function mapToObject(map:Map<String, Dynamic>):Dynamic {
		var obj:Dynamic = {};
		for (k in map.keys()) {
			Reflect.setField(obj, k, map.get(k));
		}
		return obj;
	}

	public function setTransform(obj:DisplayObject, m:xfl.core.Matrix):Void {
		var matrix = Matrix.__pool.get();
		matrix.setTo(m.a, m.b, m.c, m.d, m.tx, m.ty);
		obj.transform.matrix = matrix;
		Matrix.__pool.release(matrix);
	}

	public function setColorTransform(obj:DisplayObject, ct:xfl.core.ColorTransform):Void {
		var colorTransform = ColorTransform.__pool.get();
		colorTransform.alphaMultiplier = ct.alphaMultiplier;
		colorTransform.redMultiplier = ct.redMultiplier;
		colorTransform.greenMultiplier = ct.greenMultiplier;
		colorTransform.blueMultiplier = ct.blueMultiplier;
		colorTransform.redOffset = ct.redOffset;
		colorTransform.greenOffset = ct.greenOffset;
		colorTransform.blueOffset = ct.blueOffset;
		colorTransform.alphaOffset = ct.alphaOffset;
		obj.transform.colorTransform = colorTransform;
		ColorTransform.__pool.release(colorTransform);
	}

	public function setFilters(obj:DisplayObject, xflFilters:Array<xfl.core.Filter>):Void {
		var newFilters:Array<BitmapFilter> = [];
		var oldFilters = obj.filters;
		for (f in xflFilters) {
			var newFilter:BitmapFilter = null;
			var filterClass = getFilterClass(f._type);
			for (i in 0...oldFilters.length) {
				var of = oldFilters[i];
				if (Std.isOfType(of, filterClass)) {
					newFilter = of;
					oldFilters.splice(i, 1);
					break;
				}
			}
			if (newFilter == null)
				newFilter = createFilter(f._type);

			for (key in f.params.keys()) {
				var value = f.params.get(key);
				if (colorRegExPattern.match(key)) {
					value = Utils.hexStringToInt(value);
				}
				Reflect.setProperty(newFilter, key, value);
			}
			newFilters.push(newFilter);
		}
		obj.filters = newFilters;
	}
}

@:access(openfl.display.DisplayObject)
@:access(openfl.display.MovieClip)
@:access(openfl.geom.ColorTransform)
@:access(openfl.geom.Matrix)
@:access(xfl.factory.OpenFlFactory)
class Timeline2 extends TimelineEx {
	var factory:OpenFlFactory;
	var timeline:xfl.core.Timeline;
	var sprite:Sprite;
	var isMovieClip:Bool;
	var instanceFields:Array<String>;
	var frameDisplayObjects:Array<FrameDisplayObject> = [];
	var layers:Array<xfl.core.Layer>;

	static private var tempMatrix:Matrix = new Matrix();
	static private var tempColorTransform:ColorTransform = new ColorTransform();

	static private var tempXFLTransformComponents1:xfl.core.TransformComponents = new xfl.core.TransformComponents();
	static private var tempXFLTransformComponents2:xfl.core.TransformComponents = new xfl.core.TransformComponents();
	static private var tempXFLMatrix1:xfl.core.Matrix = new xfl.core.Matrix();
	static private var tempXFLMatrix2:xfl.core.Matrix = new xfl.core.Matrix();
	static private var tempXFLPoint:xfl.core.Point = new xfl.core.Point();

	public function new(factory:OpenFlFactory, timeline:xfl.core.Timeline) {
		super();

		if (factory.adjustFrameRate) {
			this.frameRate = factory.document.frameRate;
		}

		this.factory = factory;
		this.timeline = timeline;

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

		scenes = [new Scene("", labels, timeline.duration)];
	}

	private function sortObjectsByDepth(a:FrameDisplayObject, b:FrameDisplayObject):Int {
		return a.depth - b.depth;
	}

	private function sortLabelsByFrame(a:FrameLabel, b:FrameLabel):Int {
		return a.frame - b.frame;
	}

	public override function enterFrame2(f:Float):Void {
		var depth = 0;
		var containerDirty:Bool = false;
		var fInt = Std.int(f);

		for (layer in layers) {
			var frame = layer.getFrameAt1(fInt);
			if (frame == null)
				continue;

			// 0 - 1 represents the percentage of the tween that has been completed
			var t = Utils.clamp((f - 1 - frame.index) / frame.duration);
			var objectsOnLayer:Array<FrameDisplayObject> = [];

			var tweenShape:xfl.core.Shape = frame.tween != null && frame.tween.tweenType == SHAPE ? frame.firstShape : null;
			for (e in frame.elements) {
				if (frame.tween != null) {
					if (e == tweenShape) {
						e = xfl.core.Shape.evaluateMorphShape(tweenShape, frame.next.firstShape, cast frame.tween, t);
					}
				}
				if (e == null)
					continue;
				var o = getFrameDisplayObject(e);
				if (o == null) {
					o = new FrameDisplayObject(factory.createDisplayObjectFromElement(e), e);
					frameDisplayObjects.push(o);
				}
				if (o.lastFrame != frame) {
					factory.applyElementAttributes(o.displayObject, e);
				}
				if (o.depth != depth) {
					o.depth = depth;
					containerDirty = true;
				}

				objectsOnLayer.push(o);
				o.lastFrame = frame;
				o.used = true;
				o.element = e;
				depth++;
			}

			if (frame.tween != null) {
				var tween = frame.tween;
				switch (tween.tweenType) {
					case CLASSIC:
						var firstSymbolInstance = frame.firstSymbolInstance;
						if (firstSymbolInstance != null) {
							var classicTween:xfl.core.ClassicTween = cast tween;
							var targetFrameObject = getFrameDisplayObject(firstSymbolInstance, false);
							var nextFrame = frame.next;
							if (nextFrame != null) {
								var e1 = firstSymbolInstance;
								var e2 = nextFrame.firstSymbolInstance;
								if (e1 != null && e2 != null && e1.symbol == e2.symbol) {
									if (e1.matrix != null || e2.matrix != null) {
										var tPosition = classicTween.evaluateEase(POSITION, t);
										var tRotation = classicTween.evaluateEase(ROTATION, t);
										var tScale = classicTween.evaluateEase(SCALE, t);
										var matrix = xfl.core.Matrix.pool.get();

										xfl.core.Matrix.lerpTRS(e1.matrix, e1.origin, e2.matrix, e2.origin, tPosition, tRotation, tScale,
											classicTween.rotation, classicTween.numRotations, matrix);

										factory.setTransform(targetFrameObject.displayObject, matrix);

										if (objectsOnLayer.length > 1) {
											var invert = xfl.core.Matrix.pool.get();
											var delta = xfl.core.Matrix.pool.get();
											var temp = xfl.core.Matrix.pool.get();
											invert.copyFrom(e1.matrix).invert();
											delta.multiply(invert);
											for (o in objectsOnLayer) {
												if (o != targetFrameObject) {
													temp.copyFrom(o.element.matrix);
													temp.multiply(delta);
													factory.setTransform(o.displayObject, temp);
												}
											}
											xfl.core.Matrix.pool.release(temp);
											xfl.core.Matrix.pool.release(invert);
											xfl.core.Matrix.pool.release(delta);
										}

										xfl.core.Matrix.pool.release(matrix);
									}
									if (e1.colorTransform != null || e2.colorTransform != null) {
										var tColors = classicTween.evaluateEase(COLORS, t);
										var newColorTransform = xfl.core.ColorTransform.pool.get();
										xfl.core.ColorTransform.lerp(e1.colorTransform, e2.colorTransform, tColors, newColorTransform);
										factory.setColorTransform(targetFrameObject.displayObject, newColorTransform);
										xfl.core.ColorTransform.pool.release(newColorTransform);
									}
									if (e1.filters != null || e2.filters != null) {
										var tFilters = classicTween.evaluateEase(FILTERS, t);
										var filters = xfl.core.Filter.lerpFilters(e1.filters, e2.filters, tFilters);
										factory.setFilters(targetFrameObject.displayObject, filters);
									}
								}
							}
						}
					case MOTION:
						// todo
					default:
				}
			}
			if (layer.layerType == MASK) {
				var firstShape = frame.firstShape;
				var maskObject = firstShape != null ? getFrameDisplayObject(firstShape, false) : null;
				var maskDisplayObject = maskObject != null ? maskObject.displayObject : null;
				for (layer2 in layer.children) {
					var frame2 = layer2.getFrameAt1(fInt);
					for (fo in frameDisplayObjects) {
						if (fo.lastFrame == frame2) {
							#if (openfl >= "9.5.0")
							fo.displayObject.clippingLayer = maskDisplayObject;
							#else
							fo.displayObject.mask = maskDisplayObject;
							#end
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
			var depth = 0;
			for (o in frameDisplayObjects) {
				sprite.addChildAt(o.displayObject, depth);
				depth++;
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
		enterFrame2(1.0);
	}

	public override function initializeSprite(sprite:Sprite):Void {
		this.isMovieClip = false;
		init(sprite);
	}

	public override function attachMovieClip(movieClip:MovieClip):Void {
		this.isMovieClip = true;
		init(movieClip);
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

typedef OpenFlFactorySettings = {
	?adjustFrameRate:Bool
}

// class MorphShape extends Sprite {
// 	public var shapes(get, set):Array<Shape>;
// 	private var __shapes:Array<Shape>;
// 	function get_shapes():Array<Shape> {
// 		if (__shapes == null)
// 			return [];
// 		return __shapes.copy();
// 	}
// 	function set_shapes(value:Array<Shape>):Array<Shape> {
// 		removeChildren();
// 		if (value == null) {
// 			__shapes = null;
// 		} else {
// 			__shapes = value.copy();
// 			for (shape in __shapes) {
// 				addChild(shape);
// 			}
// 		}
// 		return __shapes;
// 	}
// }

class Group extends Sprite {
	public function new() {
		super();
	}
}

/**
	Provides support for MovieClip animations (or a single frame Sprite) when
	this class is overridden.

	For example, the OpenFL SWF library provides a Timeline generated from SWF
	assets. However, any editor that may provide UI or display elements could
	be used to generate assets for OpenFL timelines.

	To implement a custom Timeline, please override this class. Each Timeline
	can set their original animation frame rate, and can also provide Scenes or
	FrameScripts. OpenFL will automatically execute FrameScripts and request frame
	updates.

	There are currently three internal methods which should not be called by the user,
	which can be overridden to implement a new type of Timeline:

	   attachMovieClip();
	   enterFrame();
	   initializeSprite();
**/
#if !openfl_debug
@:fileXml('tags="haxe,release"')
@:noDebug
#end
class TimelineEx extends openfl.display.Timeline {
	/**
		First frame of the playback range (inclusive).
	**/
	public var startFrame(get, set):Int;

	/**
		Last frame of the playback range (inclusive).
	**/
	public var endFrame(get, set):Int;

	/**
		Playback behaviour at range boundaries.
	**/
	public var loopMode:TimelineLoopMode;

	/**
		Speed multiplier. Negative values play backwards.
	**/
	public var playbackSpeed:Float;

	@:noCompletion private var __currentFrameFloat:Float;
	@:noCompletion private var __lastFrameUpdateFloat:Float;
	@:noCompletion private var __startFrame:Int = 1;
	@:noCompletion private var __endFrame:Int = 1;
	@:noCompletion private var __loopMode:TimelineLoopMode = LOOP;
	@:noCompletion private var __playbackSpeed:Float = 1.0;

	private function new() {
		super();
		__currentFrameFloat = 1.0;
		__lastFrameUpdateFloat = Math.NaN;

		__startFrame = 1;
		__endFrame = 1;
		__loopMode = LOOP;
		__playbackSpeed = 1.0;
	}

	@:noCompletion public function enterFrame2(frame:Float):Void {}

	@:noCompletion override private function __attachMovieClip(movieClip:MovieClip):Void {
		super.__attachMovieClip(movieClip);
		if (__endFrame == 1 && __totalFrames > 0) {
			__startFrame = 1;
			__endFrame = __totalFrames;
		}
	}

	@:noCompletion override private function __enterFrame(deltaTime:Int):Void {
		if (__isPlaying) {
			#if openfl_upcoming_features
			if (__ignoreNextUpdate) {
				__ignoreNextUpdate = false;
				return;
			}
			#end

			var nextFrameFloat = __advanceTime(deltaTime);
			var nextFrame = Std.int(Math.min(Math.floor(nextFrameFloat), __totalFrames));
			var currentFrame = Std.int(Math.min(__currentFrame, __totalFrames));

			// If we crossed one or more integer frames, evaluate scripts for each
			if (nextFrame != currentFrame) {
				// Ensure scripts run in the correct order (forward only)
				var startInt = currentFrame;
				var endInt = nextFrame;

				// Wrap around total frames if needed
				if (endInt < startInt && __totalFrames > 0) {
					// loop from startInt to __totalFrames, then from 1 to endInt
					if (!__evaluateFrameScriptsRange(startInt, __totalFrames))
						return;
					__currentFrame = 1;
					__currentFrameFloat = 1.0;
					if (!__evaluateFrameScriptsRange(1, endInt))
						return;
				} else {
					if (!__evaluateFrameScriptsRange(startInt, endInt))
						return;
				}
			}

			__currentFrame = nextFrame;
			__currentFrameFloat = nextFrameFloat;
		}

		__updateSymbol2();
	}

	/**
	 * Advances the frame position based on deltaTime, respecting
	 * frameRate, playbackSpeed, loop range and loopMode.
	 */
	@:noCompletion private function __advanceTime(deltaTime:Int):Float {
		var newFrame = __currentFrameFloat;
		if (frameRate == null || frameRate <= 0) {
			newFrame = __currentFrameFloat + __playbackSpeed;
		} else {
			// effective frame rate = frameRate * speed
			var deltaFrames = (deltaTime / 1000.0) * frameRate;
			newFrame = __currentFrameFloat + (deltaFrames * __playbackSpeed);
		}
		return __applyRangeBoundaries(newFrame);
	}

	/**
	 * Clamps/loops newFrame according to startFrame, endFrame, loopMode and current direction.
	 * Also updates __direction for LOOP_REVERSE.
	 */
	@:noCompletion private function __applyRangeBoundaries(newFrame:Float):Float {
		var oldFrame = newFrame;
		var start:Float = __startFrame;
		var end:Float = __endFrame + 1;
		var len = end - start;

		switch (__loopMode) {
			case LOOP:
				var len = end - start;
				if (newFrame < start) {
					newFrame = end - __positiveMod(start - newFrame, len) + 1;
				} else if (newFrame >= end) {
					newFrame = start + __positiveMod(newFrame - start, len);
				}

			case LOOP_REVERSE:
				if (newFrame < start) {
					newFrame = start + (start - newFrame);
					if (newFrame > end)
						newFrame = end - (newFrame - end);
				} else if (newFrame >= end) {
					newFrame = end - (newFrame - end);
					if (newFrame < start)
						newFrame = start + (start - newFrame);
				}

			case PLAY_ONCE:
				if (newFrame >= end && __playbackSpeed >= 0)
					__stop();
				if (newFrame < start && __playbackSpeed <= 0)
					__stop();

			case PLAY_ONCE_REVERSE:
				if (newFrame < start && __playbackSpeed >= 0)
					__stop();
				if (newFrame >= end && __playbackSpeed <= 0)
					__stop();
		}
		if (newFrame < start)
			newFrame = start;
		if (newFrame > end)
			newFrame = end;
		return newFrame;
	}

	/**
	 * Evaluate scripts for integer frames from `from` to `to` (inclusive).
	 * Returns false if playback was stopped during a script.
	 */
	@:noCompletion private function __evaluateFrameScriptsRange(from:Int, to:Int):Bool {
		if (__frameScripts == null)
			return true;
		for (frame in from...(to + 1)) {
			if (frame == __lastFrameScriptEval)
				continue;
			__lastFrameScriptEval = frame;
			__currentFrame = frame;
			// Temporarily set __currentFrame to the integer value so that
			// the script sees the exact integer frame.
			var oldFloat = __currentFrameFloat;
			__currentFrameFloat = frame;
			__updateSymbol2();
			if (__frameScripts.exists(frame)) {
				var script = __frameScripts.get(frame);
				script(__scope);
				if (__currentFrame != frame) // possible goto inside script
					return false;
			}
			if (!__isPlaying)
				return false;
			// restore fractional part after script
			__currentFrameFloat = oldFloat;
		}
		return true;
	}

	@:noCompletion private function __goto2(frame:Float):Void {
		if (frame < 1.0)
			frame = 1.0;
		else if (frame > __totalFrames)
			frame = __totalFrames;
		var newInt = Math.floor(frame);
		__lastFrameScriptEval = -1;
		__currentFrameFloat = frame;
		__currentFrame = newInt;
		__updateSymbol2();
		// re‑evaluate scripts only for the new integer frame
		if (__frameScripts != null && __frameScripts.exists(newInt)) {
			var script = __frameScripts.get(newInt);
			__lastFrameScriptEval = newInt;
			script(__scope);
		}
	}

	@:noCompletion override private function __gotoAndPlay(frame:#if (haxe_ver >= "3.4.2") Any #else Dynamic #end, scene:String = null):Void {
		__play();
		__goto2(__resolveFrameReference2(frame));
	}

	@:noCompletion override private function __gotoAndStop(frame:#if (haxe_ver >= "3.4.2") Any #else Dynamic #end, scene:String = null):Void {
		__stop();
		__goto2(__resolveFrameReference2(frame));
	}

	@:noCompletion override private function __nextFrame():Void {
		__stop();
		__goto2(__currentFrame + 1);
	}

	@:noCompletion override private function __prevFrame():Void {
		__stop();
		__goto2(__currentFrame - 1);
	}

	@:noCompletion private function __resolveFrameReference2(frame:#if (haxe_ver >= "3.4.2") Any #else Dynamic #end):Float {
		if ((frame is Float)) {
			return cast frame;
		}
		return cast super.__resolveFrameReference(frame);
	}

	@:noCompletion private function __updateSymbol2():Void {
		var frameFloat = __currentFrameFloat;
		var frame = Math.floor(frameFloat);
		if (frame != __lastFrameUpdate) {
			__updateFrameLabel();
			__lastFrameUpdate = frame;
			enterFrame(frame);
		}
		// Always call enterFrame with the exact floating frame for interpolation
		if (frameFloat != __lastFrameUpdateFloat) {
			__lastFrameUpdateFloat = frameFloat;
			enterFrame2(frameFloat);
		}
	}

	// -----------------------------------------------------------------

	@:noCompletion override private function __updateSymbol(targetFrame:Int):Void {
		throw "use __updateSymbol2() instead";
	}

	@:noCompletion override private function __goto(frame:Int):Void {
		throw "use __goto2() instead";
	}

	// -----------------------------------------------------------------

	private inline function get_startFrame():Int {
		return __startFrame;
	}

	private function set_startFrame(value:Int):Int {
		if (value < 1)
			value = 1;
		if (value > __totalFrames)
			value = __totalFrames;
		if (value > __endFrame)
			value = __endFrame;
		__startFrame = value;
		// clamp current frame if needed
		if (__currentFrame < __startFrame)
			__goto2(__startFrame);
		if (__currentFrame > __endFrame)
			__goto2(__endFrame);
		return __startFrame;
	}

	private inline function get_endFrame():Int {
		return __endFrame;
	}

	private function set_endFrame(value:Int):Int {
		if (value == -1)
			value = __totalFrames;
		if (value < 1)
			value = 1;
		if (value > __totalFrames)
			value = __totalFrames;
		if (value < __startFrame)
			value = __startFrame;
		__endFrame = value;
		if (__currentFrame < __startFrame)
			__goto2(__startFrame);
		if (__currentFrame > __endFrame)
			__goto2(__endFrame);
		return __endFrame;
	}

	@:noCompletion private static inline function __positiveMod(v:Float, m:Float):Float {
		return ((v % m) + m) % m;
	}
}

#if !flash
#if !openfljs
#if (haxe_ver >= 4.0) enum #else @:enum #end abstract TimelineLoopMode(Null<Int>) {
	public var LOOP = 0;
	public var LOOP_REVERSE = 1;
	public var PLAY_ONCE = 2;
	public var PLAY_ONCE_REVERSE = 3;

	@:from private static function fromString(value:String):TimelineLoopMode {
		return switch (value) {
			case "loop": LOOP;
			case "loopReverse": LOOP_REVERSE;
			case "playOnce": PLAY_ONCE;
			case "playOnceReverse": PLAY_ONCE_REVERSE;
			default: null;
		}
	}

	@:to private function toString():String {
		return switch (cast this : TimelineLoopMode) {
			case TimelineLoopMode.LOOP: "loop";
			case TimelineLoopMode.LOOP_REVERSE: "loopReverse";
			case TimelineLoopMode.PLAY_ONCE: "playOnce";
			case TimelineLoopMode.PLAY_ONCE_REVERSE: "playOnceReverse";
			default: null;
		}
	}
}
#else
@SuppressWarnings("checkstyle:FieldDocComment") #if (haxe_ver >= 4.0) enum #else @:enum #end abstract TimelineLoopMode(String) from String to String {
	public var LOOP = "loop";
	public var LOOP_REVERSE = "loopReverse";
	public var PLAY_ONCE = "playOnce";
	public var PLAY_ONCE_REVERSE = "playOnceReverse";
}
#end
#end

@:access(xfl.factory.TimelineEx)
class MovieClip2 extends MovieClip {
	public var playbackSpeed(get, set):Float;
	public var endFrame(get, set):Int;
	public var loopMode(get, set):TimelineLoopMode;
	public var startFrame(get, set):Int;

	function get_playbackSpeed():Float {
		return cast(__timeline, TimelineEx).__playbackSpeed;
	}

	function set_playbackSpeed(value:Float):Float {
		return cast(__timeline, TimelineEx).__playbackSpeed = value;
	}

	function get_loopMode():TimelineLoopMode {
		return cast(__timeline, TimelineEx).__loopMode;
	}

	function set_loopMode(value:TimelineLoopMode):TimelineLoopMode {
		return cast(__timeline, TimelineEx).__loopMode = value;
	}

	function get_startFrame():Int {
		return cast(__timeline, TimelineEx).__startFrame;
	}

	function set_startFrame(value:Int):Int {
		return cast(__timeline, TimelineEx).__startFrame = value;
	}

	function get_endFrame():Int {
		return cast(__timeline, TimelineEx).__endFrame;
	}

	function set_endFrame(value:Int):Int {
		return cast(__timeline, TimelineEx).__endFrame = value;
	}

	public function new() {
		super();
	}
}

@:access(openfl.display.Graphics)
class Bundler {
	public var factory:OpenFlFactory;

	var t:Int = 0;
	var table:Map<String, Int> = new Map<String, Int>();

	public function new(factory:OpenFlFactory) {
		this.factory = factory;
		t = Lib.getTimer();
	}

	function processShape(xflShape:xfl.core.Shape) {
		var shape:Shape = cast factory.createDisplayObjectFromElement(xflShape);

		// var hash = Utils.hash(xflShape);
		// if (!table.exists(hash)) {
		// 	var buffer = Context3DGraphics.buildBuffer(shape.graphics);
		// 	table.set(hash, );
		// }
		// xflShape.hash = hash;
	}

	function processGroup(group:xfl.core.Group) {
		for (element in group.elements) {
			processElement(element);
		}
	}

	function processElement(element:xfl.core.Element) {
		switch (element._type) {
			case SHAPE:
				processShape(cast element);
			case GROUP:
				processGroup(cast element);
			default:
		}
	}

	public function bundle() {
		var document = factory.document;
		var timelines = document.timelines.toArray();
		timelines = timelines.concat([for (symbol in document.symbols) symbol.timeline]);
		for (timeline in timelines) {
			for (layer in timeline.layers) {
				for (frame in layer.frames) {
					for (element in frame.elements) {
						processElement(element);
					}
				}
			}
		}
	}
}
