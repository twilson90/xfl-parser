package xfl;

import haxe.io.Bytes;
import haxe.io.BytesInput;
import haxe.io.BytesData;
import haxe.io.Path;
#if sys
import sys.FileSystem;
import sys.io.File;
#end

/**
 * A simple font metrics calculator for TTF/OTF files.
 * Parses required tables and measures text with given parameters.
 */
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
	public var y:Float; // baseline of first line
	public var maxLineWidth:Float;
	public var currentLineWidth:Float;
	public var lineCount:Int;
	public var lineStartIndex:Int; // first glyph index of current line
	public var prevGlyph:Int;
	public var rect:Rectangle;
	public var lines:Array<Rectangle>;

	public function new() {
		reset();
	}

	public function endLine():Void {
		var start = lineStartIndex;
		var end = glyphs.length;

		if (start == end)
			return;

		var usableWidth = (width != null) ? width - leftMargin - rightMargin : currentLineWidth;
		var offset = 0.0;

		switch (alignment) {
			case "center":
				offset = (usableWidth - currentLineWidth) / 2;
			case "right":
				offset = usableWidth - currentLineWidth;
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
		x = leftMargin;
		y += lineHeight;
		currentLineWidth = 0;
		prevGlyph = -1;

		lines.push(line);
	}

	public function reset() {
		glyphs = [];
		x = 0;
		y = 0;
		maxLineWidth = 0.0;
		currentLineWidth = 0.0;
		lineCount = 1;
		lineStartIndex = 0; // first glyph index of current line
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

	public function addTextRun(text:String, ?options:TextOptions) {
		if (options == null)
			options = {};

		var font = Font.getFont(options.font != null ? options.font : "Arial");
		var fontData = font.data;
		var size = options.size != null ? options.size : 12;
		var scale = size / fontData.unitsPerEm;

		kerning = options.kerning != null ? options.kerning : true;
		letterSpacing = options.letterSpacing != null ? options.letterSpacing : 0.0;

		if (currentLineWidth == 0.0) {
			lineHeight = options.lineHeight != null ? options.lineHeight : (fontData.ascent - fontData.descent + fontData.lineGap) * scale;
			leftMargin = options.leftMargin != null ? options.leftMargin : 0.0;
			rightMargin = options.rightMargin != null ? options.rightMargin : 0.0;
			topMargin = options.topMargin != null ? options.topMargin : 0.0;
			alignment = options.alignment != null ? options.alignment : "left";
			x = leftMargin;
			y += topMargin + lineHeight; // baseline of first line
		}
		prevGlyph = -1;

		for (i in 0...text.length) {
			var charCode = text.charCodeAt(i);

			// Handle newline
			if (charCode == 10) // '\n'
			{
				endLine();
				continue;
			}

			var gid = fontData.cmap.exists(charCode) ? fontData.cmap.get(charCode) : 0;

			var adv = (gid < fontData.advanceWidths.length) ? fontData.advanceWidths[gid] : 0;
			var gWidth = adv * scale;
			var kern = 0.0;

			if (kerning && prevGlyph != -1) {
				if (fontData.kerning.exists(prevGlyph) && fontData.kerning.get(prevGlyph).exists(gid))
					kern = fontData.kerning.get(prevGlyph).get(gid) * scale;
			}

			var glyphAdvance = gWidth + kern;

			// Wrap check (before placing glyph)
			if (wrap && width != null) {
				var usableWidth = width - leftMargin - rightMargin;

				if (currentLineWidth + glyphAdvance > usableWidth && currentLineWidth > 0) {
					endLine();
				}
			}

			glyphs.push({
				glyphId: gid,
				charCode: charCode,
				x: x,
				y: y,
				advance: glyphAdvance
			});

			x += glyphAdvance + letterSpacing;
			currentLineWidth += glyphAdvance + letterSpacing;

			prevGlyph = gid;
		}

		maxLineWidth = Math.max(maxLineWidth, currentLineWidth);
	}
}

// -----------------------------------------------------------------------------
// Type definitions for options and results
// -----------------------------------------------------------------------------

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
	advance:Float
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
