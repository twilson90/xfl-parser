package xfl.text;

import xfl.XFLDocument;

class TextMetrics {
	public var wrap:Bool;
	public var width:Null<Float>;

	var lineHeight:Float;
	var leftMargin:Float;
	var rightMargin:Float;
	var topMargin:Float;
	var kerning:Bool;
	var letterSpacing:Float;
	var alignment:String;

	public var glyphs:Array<GlyphPosition>;
	public var x:Float;
	public var y:Float;
	public var maxLineWidth:Float;
	public var currentLineWidth:Float;
	public var lineCount:Int;
	public var lineStartIndex:Int;
	public var prevGlyph:Int;
	public var rect:Rectangle;
	public var lines:Array<Rectangle>;

	private function new() {
		glyphs = [];
		x = 0;
		y = 0;
		maxLineWidth = 0.0;
		currentLineWidth = 0.0;
		lineCount = 1;
		lineStartIndex = 0;
		prevGlyph = -1;
		rect = new Rectangle();
		lines = [];
		leftMargin = 0;
		rightMargin = 0;
		topMargin = 0;
		kerning = false;
		letterSpacing = 0.0;
		alignment = "left";
		lineHeight = 0;
	}

	public static function getTextMetrics(textField:XFLTextField):TextMetrics {
		var m = new TextMetrics();
		m.wrap = textField.wrap;
		m.width = textField.width > 0 ? textField.width : null;

		var text = textField.text;
		var textFormats = textField.textFormats;
		if (text == null || text.length == 0)
			return m;
		if (textFormats == null || textFormats.length == 0)
			return m;

		// Resolve per-character format.
		var defaultFormat = textFormats[textFormats.length - 1];
		var charFormats:Array<XFLTextFormat> = [for (i in 0...text.length) defaultFormat];
		for (f in textFormats) {
			if (f == defaultFormat || f.beginIndex < 0)
				continue;
			var start = f.beginIndex;
			var end = f.endIndex < 0 ? text.length - 1 : f.endIndex;
			if (end >= text.length)
				end = text.length - 1;
			for (i in start...(end + 1))
				charFormats[i] = f;
		}

		// Line metrics from the DEFAULT format.
		var firstData = Font.getFont(defaultFormat.font).data;
		var firstScale = defaultFormat.size / firstData.unitsPerEm;
		var firstBaselineUnits:Int;

		// CFF/OTF fonts use OS/2 typographic metrics; TTF uses hhea.
		var ascUnits:Int, descUnits:Int, gapUnits:Int;
		if (firstData.isCFF && firstData.hasOS2) {
			ascUnits = firstData.typoAscender;
			descUnits = firstData.typoDescender;
			gapUnits = firstData.typoLineGap;
			firstBaselineUnits = firstData.winAscent;
		} else {
			ascUnits = firstData.ascent;
			descUnits = firstData.descent;
			gapUnits = firstData.lineGap;
			firstBaselineUnits = firstData.ascent;
		}

		var ascentPx = ascUnits * firstScale;
		var descentPx = -descUnits * firstScale;
		var lineGapPx = gapUnits * firstScale;
		var firstBaselinePx = firstBaselineUnits * firstScale;

		var advance = (defaultFormat.lineHeight != null && defaultFormat.lineHeight > 0) ? defaultFormat.lineHeight : ascentPx + descentPx;
		if (defaultFormat.lineSpacing != null)
			advance += defaultFormat.lineSpacing;
		if (firstData.isCFF) {
			advance += lineGapPx;
		}
		if (advance <= 0)
			advance = defaultFormat.size;

		m.lineHeight = advance;
		m.leftMargin = defaultFormat.leftMargin;
		m.rightMargin = defaultFormat.rightMargin;
		m.topMargin = 0.0;
		m.alignment = switch (defaultFormat.alignment) {
			case RIGHT: "right";
			case CENTER: "center";
			default: "left";
		};

		m.x = 0.0;
		m.y = m.topMargin + firstBaselinePx;

		// Indent applies to the first line of each paragraph, not to
		// lines produced by wrapping.
		var paragraphStart = true;

		var i = 0;
		while (i < text.length) {
			var ch = text.charCodeAt(i);

			if (ch == 0x0D || ch == 0x0A) {
				m.endLine();
				paragraphStart = true;
				i++;
				if (ch == 0x0D && i < text.length && text.charCodeAt(i) == 0x0A)
					i++;
				continue;
			}

			var f = charFormats[i];
			var fontData = Font.getFont(f.font).data;
			var scale = f.size / fontData.unitsPerEm;
			var kerning = f.kerning;
			var letterSpacing = f.letterSpacing != null ? f.letterSpacing : 0.0;

			var gid = fontData.cmap.exists(ch) ? fontData.cmap.get(ch) : 0;
			var adv = (gid < fontData.advanceWidths.length) ? fontData.advanceWidths[gid] : 0;
			var gWidth = adv * scale;
			var kern = 0.0;

			if (kerning && m.prevGlyph != -1) {
				if (fontData.kerning.exists(m.prevGlyph) && fontData.kerning.get(m.prevGlyph).exists(gid))
					kern = fontData.kerning.get(m.prevGlyph).get(gid) * scale;
			}

			var glyphAdvance = gWidth + kern;

			var firstOnLine = (m.glyphs.length == m.lineStartIndex);

			// Indent is added only to the first glyph of a paragraph.
			var indent = 0.0;
			if (firstOnLine && paragraphStart && f.indent != 0.0)
				indent = f.indent;
			if (firstOnLine)
				paragraphStart = false;

			var contribution = Math.max(0.001, indent + glyphAdvance + letterSpacing);

			// ---- Wrap check ----
			if (m.wrap && m.width != null && !firstOnLine) {
				var usableWidth = m.width - m.leftMargin - m.rightMargin + 2.0;

				if (m.currentLineWidth + contribution > usableWidth) {
					var breakAt = -1;
					var j = m.glyphs.length - 1;
					while (j >= m.lineStartIndex) {
						var gc = m.glyphs[j].charCode;
						if (gc == 0x20 || gc == 0x09) {
							breakAt = j;
							break;
						}
						j--;
					}

					if (breakAt >= m.lineStartIndex) {
						var from = breakAt + 1;
						var carry = m.glyphs.splice(from, m.glyphs.length - from);

						m.currentLineWidth = 0.0;
						for (k in m.lineStartIndex...m.glyphs.length) {
							var g = m.glyphs[k];
							var gls = (g.format != null && g.format.letterSpacing != null) ? g.format.letterSpacing : 0.0;
							m.currentLineWidth += g.advance + gls;
						}

						m.endLine();

						for (g in carry) {
							var gls = (g.format != null && g.format.letterSpacing != null) ? g.format.letterSpacing : 0.0;
							g.x = m.x;
							g.y = m.y;
							m.glyphs.push(g);
							m.x += g.advance + gls;
							m.currentLineWidth += g.advance + gls;
						}
						m.prevGlyph = carry.length > 0 ? carry[carry.length - 1].glyphId : -1;
					} else {
						m.endLine();
					}
				}
			}
			// ---- end wrap ----

			m.glyphs.push({
				glyphId: gid,
				charCode: ch,
				x: m.x + indent,
				y: m.y,
				advance: glyphAdvance,
				format: f
			});

			m.x += contribution;
			m.currentLineWidth += contribution;
			m.prevGlyph = gid;
			i++;
		}

		m.endLine();
		m.maxLineWidth = Math.max(m.maxLineWidth, m.currentLineWidth);
		return m;
	}

	private function endLine():Void {
		var start = lineStartIndex;
		var end = glyphs.length;
		if (start == end)
			return;

		var format = glyphs[end - 1].format;

		// Width of visible glyphs — trailing whitespace must not affect alignment.
		var visibleWidth = 0.0;
		for (i in start...end) {
			var g = glyphs[i];
			if (g.charCode != 0x20 && g.charCode != 0x09) {
				var w = g.x + g.advance;
				if (w > visibleWidth)
					visibleWidth = w;
			}
		}
		if (visibleWidth <= 0)
			visibleWidth = currentLineWidth;

		var offset = 0.0;
		if (format != null) {
			var usableLeft = format.leftMargin;
			if (width != null && width > 0) {
				var usableRight = width - format.rightMargin;
				var usableWidth = usableRight - usableLeft;
				offset = switch (format.alignment) {
					case RIGHT: usableRight - visibleWidth;
					case CENTER: usableLeft + (usableWidth - visibleWidth) * 0.5;
					default: usableLeft;
				};
			} else {
				offset = usableLeft;
			}
		}

		var line = new Rectangle();
		for (i in start...end) {
			var g = glyphs[i];
			g.x += offset;
			line.expand(g.x, g.y - lineHeight, g.advance, lineHeight);
		}
		rect.expandWithRect(line);

		lineStartIndex = end;
		maxLineWidth = Math.max(maxLineWidth, currentLineWidth);
		x = 0.0;
		y += lineHeight;
		currentLineWidth = 0;
		prevGlyph = -1;

		lines.push(line);
	}
}

typedef TextOptions = {
	?font:String,
	?size:Float,
	?kerning:Bool,
	?letterSpacing:Float,
	?lineHeight:Float,
	?leftMargin:Float,
	?rightMargin:Float,
	?topMargin:Float,
	?alignment:String
}

typedef GlyphPosition = {
	glyphId:Int,
	charCode:Int,
	x:Float,
	y:Float,
	advance:Float,
	format:XFLTextFormat
}

class Rectangle {
	var x:Float = Math.NaN;
	var y:Float = Math.NaN;
	var width:Float = Math.NaN;
	var height:Float = Math.NaN;

	public function new() {}

	public function expandWithRect(other:Rectangle) {
		expand(other.x, other.y, other.width, other.height);
	}

	public function expand(ox:Float, oy:Float, ow:Float, oh:Float) {
		if (Math.isNaN(x) || Math.isNaN(y) || Math.isNaN(width) || Math.isNaN(height)) {
			x = ox;
			y = oy;
			width = ow;
			height = oh;
		} else {
			var right = x + width;
			var bottom = y + height;
			x = Math.min(x, ox);
			y = Math.min(y, oy);
			right = Math.max(right, ox + ow - x);
			bottom = Math.max(bottom, oy + oh - y);
			width = right - x;
			height = bottom - y;
		}
	}
}
