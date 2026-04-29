package xfl.factory;

import haxe.crypto.Base64;
import sys.io.File;
import xfl.XFLDocument;
import xfl.Utils;
import xfl.Font;
import xfl.TextMetrics;

using StringTools;

class SVGSerializer {
	public var svg:Xml;
	public var defs:Xml;
	public var includeLibrary:Bool;
	public var useReferences:Bool;
	public var inlineBitmaps:Bool;
	public var basePath:String;
	public var bitmaps:Map<String, Xml>;
	public var symbols:Map<String, Xml>;
	public var patterns:Map<String, Xml>;
	public var colorMatrices:Map<String, Xml>;

	public function new(doc:XFLDocument, ?settings:SVGSerializerSettings) {
		if (settings == null)
			settings = {};
		this.includeLibrary = settings.includeLibrary != null ? settings.includeLibrary : true;
		this.useReferences = settings.useReferences != null ? settings.useReferences : true;
		this.inlineBitmaps = settings.inlineBitmaps != null ? settings.inlineBitmaps : false;
		this.basePath = settings.basePath != null ? settings.basePath : "./export";

		svg = Xml.createElement("svg");
		svg.set("xmlns", "http://www.w3.org/2000/svg");
		svg.set("viewBox", "0 0 " + doc.width + " " + doc.height);

		defs = Xml.createElement("defs");
		svg.addChild(defs);

		if (useReferences) {
			bitmaps = new Map<String, Xml>();
			symbols = new Map<String, Xml>();
		}
		patterns = new Map<String, Xml>();
		colorMatrices = new Map<String, Xml>();

		if (includeLibrary && useReferences) {
			for (symbol in doc.symbols) {
				symbolToSVG(symbol);
			}
		}

		for (timeline in doc.timelines) {
			for (layer in timeline.layers) {
				if (layer.frames.length > 0) {
					var frameSvg = frameToSVG(layer.frames[0]);
					if (frameSvg.firstElement() != null) {
						svg.addChild(frameSvg);
					}
				}
			}
		}
	}

	private function _symbolToSVG(symbol:XFLSymbol):Xml {
		var g = Xml.createElement("g");
		for (layer in symbol.timeline.layers) {
			if (layer.frames.length > 0) {
				var frameSvg = frameToSVG(layer.frames[0]);
				g.addChild(frameSvg);
			}
		}
		return g;
	}

	public function bitmapToSVG(bitmap:XFLBitmap):Xml {
		var image = Xml.createElement("image");
		var href:String;

		if (inlineBitmaps) {
			var data = File.getBytes(bitmap.externalFilePath);
			var mime = ImageTypeDetection.detectMime(data);
			href = "data:" + mime + ";base64," + Base64.encode(data);
		} else {
			href = ~/\\/.replace(bitmap.externalFilePath, "/");
			if (basePath != null) {
				href = Utils.relativePath(basePath, href);
			}
		}
		image.set("href", href);
		image.set("width", Std.string(bitmap.width));
		image.set("height", Std.string(bitmap.height));
		bitmaps.set(bitmap.name, image);
		return image;
	}

	public function symbolToSVG(symbol:XFLSymbol):Xml {
		if (useReferences) {
			if (!symbols.exists(symbol.name)) {
				var g = _symbolToSVG(symbol);
				g.set("id", "symbol_" + symbol.name);
				symbols.set(symbol.name, g);
				defs.addChild(g);
			}
			return symbols.get(symbol.name);
		} else {
			return _symbolToSVG(symbol);
		}
	}

	public function frameToSVG(frame:XFLFrame):Xml {
		var g = Xml.createElement("g");
		for (element in frame.elements) {
			switch element.type {
				case SHAPE:
					var shape:XFLShape = cast element;
					var shapeSvg = shapeToSVG(shape);
					g.addChild(shapeSvg);
				case SYMBOL_INSTANCE:
					var instance:XFLSymbolInstance = cast element;
					var instanceSvg = symbolInstanceToSVG(instance);
					g.addChild(instanceSvg);
				case BITMAP_INSTANCE:
					var instance:XFLBitmapInstance = cast element;
					var instanceSvg = bitmapInstanceToSVG(instance);
					g.addChild(instanceSvg);
				case TEXT_FIELD:
					var textField:XFLTextField = cast element;
					var textFieldSvg = textFieldToSVG(textField);
					g.addChild(textFieldSvg);
				default:
					throw "Unknown element type: " + element.type;
			}
		}
		return g;
	}

	public function shapeToSVG(shape:XFLShape):Xml {
		var g = Xml.createElement("g");
		for (edge in shape.edges) {
			var commands = "";
			var x = 0.0;
			var y = 0.0;
			var startX = 0.0;
			var startY = 0.0;
			for (command in edge.commands) {
				switch command.type {
					case MOVE_TO:
						if (x != command.values[0] || y != command.values[1]) {
							startX = x = command.values[0];
							startY = y = command.values[1];
							commands += "M" + command.values.join(" ");
						}
					case LINE_TO:
						x = command.values[0];
						y = command.values[1];
						commands += "L" + command.values.join(" ");
						if (startX == x && startY == y) {
							commands += "Z";
						}
					case CURVE_TO:
						x = command.values[2];
						y = command.values[3];
						commands += "Q" + command.values.join(" ");
						if (startX == x && startY == y) {
							commands += "Z";
						}
					default:
						throw "Unknown path command type: " + command.type;
				}
			}
			var path = Xml.createElement("path");
			path.set("d", commands);
			if (edge.hasFillStyle) {
				switch edge.fillStyle.fill.type {
					case SOLID_FILL:
						var fill:XFLSolidFill = cast edge.fillStyle.fill;
						path.set("fill", fill.color);
						path.set("fill-opacity", Std.string(fill.alpha));
					case GRADIENT_FILL:
						var fill:XFLGradientFill = cast edge.fillStyle.fill;
						var gradient = gradientFillToSVG(fill);
						path.set("fill", "url(#" + gradient.get("id") + ")");
					case BITMAP_FILL:
						var fill:XFLBitmapFill = cast edge.fillStyle.fill;
						var pattern = bitmapFillToSVG(fill);
						path.set("fill", "url(#" + pattern.get("id") + ")");
				}
			} else {
				path.set("fill", "none");
			}
			if (edge.hasLineStyle) {
				var lineStyle = edge.lineStyle;
				path.set("stroke-width", Std.string(lineStyle.weight));
				if (lineStyle.caps != null) {
					path.set("stroke-linecap", switch lineStyle.caps {
						case NONE: "butt";
						case ROUND: "round";
						case SQUARE: "square";
					});
				}
				if (lineStyle.joints != null) {
					path.set("stroke-linejoin", switch edge.lineStyle.joints {
						case MITER: "miter";
						case ROUND: "round";
						case BEVEL: "bevel";
					});
				}
				if (lineStyle.miterLimit != 4.0) {
					path.set("stroke-miterlimit", Std.string(lineStyle.miterLimit));
				}
				switch lineStyle.fill.fill.type {
					case SOLID_FILL:
						var fill:XFLSolidFill = cast edge.lineStyle.fill.fill;
						path.set("stroke", fill.color);
						path.set("stroke-opacity", Std.string(fill.alpha));
					case GRADIENT_FILL:
						var fill:XFLGradientFill = cast edge.lineStyle.fill.fill;
						var gradient = gradientFillToSVG(fill);
						path.set("stroke", "url(#" + gradient.get("id") + ")");
					case BITMAP_FILL:
						var fill:XFLBitmapFill = cast edge.lineStyle.fill.fill;
						var pattern = bitmapFillToSVG(fill);
						path.set("stroke", "url(#" + pattern.get("id") + ")");
				}
			}
			g.addChild(path);
		}
		applyElementAttributes(g, shape);
		return g;
	}

	public function symbolInstanceToSVG(instance:XFLSymbolInstance):Xml {
		var g = Xml.createElement("g");
		var ref:Xml;
		if (useReferences) {
			ref = Xml.createElement("use");
			ref.set("href", "#symbol_" + instance.symbol.name);
		} else {
			ref = symbolToSVG(instance.symbol);
		}
		g.addChild(ref);
		applyElementAttributes(g, instance);
		return g;
	}

	public function bitmapInstanceToSVG(instance:XFLBitmapInstance):Xml {
		var g = Xml.createElement("g");
		var ref = bitmapToSVG(instance.bitmap);
		g.addChild(ref);
		applyElementAttributes(g, instance);
		return g;
	}

	public function textFieldToSVG(textField:XFLTextField):Xml {
		var text = textField.text;
		if (textField.password) {
			var masked = "";
			for (i in 0...text.length)
				masked += "•";
			text = masked;
		}

		if (!textField.multiline) {
			text = (~/\r?\n+/g).split(text).join(" ");
		}

		var textMetrics = new TextMetrics();
		textMetrics.wrap = textField.wrap;
		textMetrics.width = textField.width;
		var textNode = Xml.createElement("text");
		textNode.set("text-rendering", "geometricPrecision");

		for (i in 0...textField.textFormats.length) {
			var textFormat = textField.textFormats[i];
			textMetrics.addTextRun(text.substring(textFormat.beginIndex, textFormat.endIndex), {
				font: textFormat.font,
				size: textFormat.size,
				kerning: textFormat.kerning,
				lineHeight: textFormat.lineHeight,
				leftMargin: textFormat.leftMargin,
				rightMargin: textFormat.rightMargin,
				letterSpacing: textFormat.letterSpacing,
				alignment: textFormat.alignment
			});

			if (i == textField.textFormats.length - 1)
				textMetrics.endLine();

			var style:String = "normal";
			var weight:String = "400";

			var font = Font.getFont(textFormat.font);

			var normalized = (~/[^a-z]/g).replace(textFormat.font.toLowerCase(), "");

			if (normalized.indexOf("italic") >= 0 || normalized.indexOf("oblique") >= 0)
				style = "italic";

			if (normalized.indexOf("thin") >= 0)
				weight = "100";
			if (normalized.indexOf("extralight") >= 0 || normalized.indexOf("ultralight") >= 0)
				weight = "200";
			if (normalized.indexOf("light") >= 0)
				weight = "300";
			if (normalized.indexOf("regular") >= 0 || normalized.indexOf("normal") >= 0)
				weight = "400";
			if (normalized.indexOf("medium") >= 0)
				weight = "500";
			if (normalized.indexOf("semibold") >= 0 || normalized.indexOf("demibold") >= 0)
				weight = "600";
			if (normalized.indexOf("bold") >= 0)
				weight = "700";
			if (normalized.indexOf("extrabold") >= 0 || normalized.indexOf("ultrabold") >= 0)
				weight = "800";
			if (normalized.indexOf("black") >= 0 || normalized.indexOf("heavy") >= 0)
				weight = "900";

			var tspan = Xml.createElement("tspan");
			tspan.set("font-family", font.familyName);
			tspan.set("font-size", Std.string(textFormat.size));
			tspan.set("fill", textFormat.color);
			if (style != "normal")
				tspan.set("font-style", style);
			if (weight != "400")
				tspan.set("font-weight", weight);

			for (glyph in textMetrics.glyphs) {
				var glyphSpan = Xml.createElement("tspan");
				glyphSpan.set("x", Std.string(glyph.x));
				glyphSpan.set("y", Std.string(glyph.y));
				glyphSpan.addChild(Xml.createPCData(String.fromCharCode(glyph.charCode)));
				tspan.addChild(glyphSpan);
			}
			textNode.addChild(tspan);
		}

		applyElementAttributes(textNode, textField);
		return textNode;
	}

	public function applyElementAttributes(g:Xml, element:XFLElement) {
		if (!element.matrix.isIdentity) {
			g.set("transform", matrixToSVGTransform(element.matrix));
			if (element.origin != null) {
				g.set("transform-origin", element.origin.x + " " + element.origin.y);
			}
		}

		var filters:Array<Xml> = [];
		if (element.colorTransform != null) {
			filters.push(colorTransformToSVGFilter(element.colorTransform));
		}
		if (element.filters != null && element.filters.length > 0) {
			for (filter in element.filters) {
				var svgFilter = filterToSVGFilter(filter);
				if (svgFilter != null)
					filters.push(svgFilter);
			}
		}
		if (filters != null && filters.length > 0) {
			g.set("filter", filters.map((filter) -> "url(#" + filter.get("id") + ")").join(" "));
		}
	}

	public function matrixToSVGTransform(matrix:XFLMatrix):String {
		return "matrix(" + matrix.a + " " + matrix.b + " " + matrix.c + " " + matrix.d + " " + matrix.tx + " " + matrix.ty + ")";
	}

	public function gradientFillToSVG(gradient:XFLGradientFill):Xml {
		var hash = gradient.hash;
		if (!patterns.exists(hash)) {
			var pattern:Xml = null;
			switch (gradient.gradientType) {
				case LINEAR:
					pattern = Xml.createElement("linearGradient");
					pattern.set("id", "linearGradient_" + hash);
					pattern.set("x1", "-819.2");
					pattern.set("y1", "0");
					pattern.set("x2", "819.2");
					pattern.set("y2", "0");
					pattern.set("gradientUnits", "userSpaceOnUse");
					pattern.set("gradientTransform", matrixToSVGTransform(gradient.matrix));
				case RADIAL:
					pattern = Xml.createElement("radialGradient");
					pattern.set("id", "radialGradient_" + hash);
					pattern.set("cx", "0");
					pattern.set("cy", "0");
					pattern.set("fx", "0");
					pattern.set("fy", "0");
					pattern.set("r", "819.2");
					pattern.set("gradientUnits", "userSpaceOnUse");
					pattern.set("gradientTransform", matrixToSVGTransform(gradient.matrix));
			}
			for (entry in gradient.entries) {
				var stop = Xml.createElement("stop");
				stop.set("offset", Std.string(entry.ratio * 100) + "%");
				stop.set("stop-color", entry.color);
				stop.set("stop-opacity", Std.string(entry.alpha));
				pattern.addChild(stop);
			}
			patterns.set(hash, pattern);
			defs.addChild(pattern);
		}
		return patterns.get(hash);
	}

	public function filterToSVGFilter(filter:XFLFilter):Xml {
		var filterEl = Xml.createElement("filter");
		filterEl.set("id", "filter_" + filter.hash);
		switch (filter.type) {
			case BLUR:
				var blurEl = Xml.createElement("feGaussianBlur");
				blurEl.set("in", "SourceGraphic");
				var blurX = filter.params.exists("blurX") ? filter.params.get("blurX") : 0.0;
				var blurY = filter.params.exists("blurY") ? filter.params.get("blurY") : 0.0;
				blurEl.set("stdDeviation", Std.string((blurX + blurY) / 2.0));
				filterEl.addChild(blurEl);
			case DROP_SHADOW:
				var feDropShadow = Xml.createElement("feDropShadow");
				feDropShadow.set("in", "SourceGraphic");
				var distance = filter.params.exists("distance") ? filter.params.get("distance") : 0.0;
				var angle = filter.params.exists("angle") ? filter.params.get("angle") : 0.0;
				var dx = distance * Math.cos(angle * Math.PI / 180.0);
				var dy = distance * Math.sin(angle * Math.PI / 180.0);
				var blurX = filter.params.exists("blurX") ? filter.params.get("blurX") : 0.0;
				var blurY = filter.params.exists("blurY") ? filter.params.get("blurY") : 0.0;
				feDropShadow.set("stdDeviation", Std.string((blurX + blurY) / 2.0));
				feDropShadow.set("dx", Std.string(dx));
				feDropShadow.set("dy", Std.string(dy));
				var opacity = filter.params.exists("opacity") ? filter.params.get("opacity") : 1.0;
				feDropShadow.set("flood-opacity", Std.string(opacity));
				filterEl.addChild(feDropShadow);
			case GLOW:
				var feColorMatrix = colorTransformToSVGFilter(XFLColorTransform.fromColor(filter.params.exists("color") ? filter.params.get("color") : "#ff0000"));
				var feBlur = Xml.createElement("feGaussianBlur");
				var blurX = filter.params.exists("blurX") ? filter.params.get("blurX") : 0.0;
				var blurY = filter.params.exists("blurY") ? filter.params.get("blurY") : 0.0;
				feBlur.set("stdDeviation", Std.string((blurX + blurY) / 2.0));
				feBlur.set("result", "coloredBlur");
				var feMerge = Xml.createElement("feMerge");
				var mergeNode1 = Xml.createElement("feMergeNode");
				mergeNode1.set("in", "coloredBlur");
				feMerge.addChild(mergeNode1);
				var mergeNode2 = Xml.createElement("feMergeNode");
				mergeNode2.set("in", "SourceGraphic");
				feMerge.addChild(mergeNode2);
				filterEl.addChild(feColorMatrix);
				filterEl.addChild(feBlur);
				filterEl.addChild(feMerge);
			case BEVEL:
				// todo
			case GRADIENT_GLOW:
				// todo
			case GRADIENT_BEVEL:
				// todo
			case ADJUST_COLOR:
				// todo
			default:
				throw "Unsupported filter type: " + filter.type;
		}
		if (filterEl.firstElement() == null)
			return null;

		defs.addChild(filterEl);
		return filterEl;
	}

	public function colorTransformToSVGFilter(colorTransform:XFLColorTransform):Xml {
		var hash = colorTransform.hash;
		if (!colorMatrices.exists(hash)) {
			var filter = Xml.createElement("filter");
			filter.set("id", "colorMatrix_" + hash);
			var colorMatrix = Xml.createElement("feColorMatrix");
			colorMatrix.set("in", "SourceGraphic");
			colorMatrix.set("id", "colorMatrix_" + hash);
			colorMatrix.set("type", "matrix");
			/*
				| rM  0   0   0   rO |
				| 0   gM  0   0   gO |
				| 0   0   bM  0   bO |
				| 0   0   0   aM  aO |
			 */
			var r = colorTransform.redMultiplier + " 0 0 0 " + colorTransform.redOffset / 255;
			var g = "0 " + colorTransform.greenMultiplier + " 0 0 " + colorTransform.greenOffset / 255;
			var b = "0 0 " + colorTransform.blueMultiplier + " 0 " + colorTransform.blueOffset / 255;
			var a = "0 0 0 " + colorTransform.alphaMultiplier + " " + colorTransform.alphaOffset / 255;
			colorMatrix.set("values", r + " " + g + " " + b + " " + a);
			colorMatrices.set(hash, colorMatrix);
			filter.addChild(colorMatrix);
			defs.addChild(filter);
		}
		return colorMatrices.get(hash);
	}

	public function bitmapFillToSVG(fill:XFLBitmapFill):Xml {
		if (!patterns.exists(fill.hash)) {
			var pattern = Xml.createElement("pattern");
			pattern.set("id", "bitmapFill_" + fill.hash);
			pattern.set("width", Std.string(fill.bitmap.width));
			pattern.set("height", Std.string(fill.bitmap.height));
			var patternTransform = fill.matrix.clone();
			pattern.set("patternTransform", matrixToSVGTransform(patternTransform));
			pattern.set("patternUnits", "userSpaceOnUse");
			patterns.set(fill.hash, pattern);
			var image = bitmapToSVG(fill.bitmap);
			pattern.addChild(image);
			defs.addChild(pattern);
		}
		return patterns.get(fill.hash);
	}

	public function toString():String {
		return haxe.xml.Printer.print(svg, true);
	}
}

typedef SVGSerializerSettings = {
	?includeLibrary:Bool,
	?useReferences:Bool,
	?inlineBitmaps:Bool,
	?basePath:String,
}
