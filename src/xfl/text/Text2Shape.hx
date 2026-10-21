package xfl.text;

import xfl.XFLDocument;

class Text2Shape {
	public static function convert(textField:XFLTextField):XFLShape {
		var shape = new XFLShape();
		var metrics = TextMetrics.getTextMetrics(textField);

		// One fill style per unique format instance.
		var fillStyleOf = new Map<XFLTextFormat, Int>();
		for (g in metrics.glyphs) {
			var f = g.format;
			if (fillStyleOf.exists(f))
				continue;
			shape.fillStyles.push(new XFLFillStyle(new XFLSolidFill(f.color, f.alpha)));
			fillStyleOf.set(f, shape.fillStyles.length - 1);
		}

		// Emit each glyph at the position TextMetrics laid it out.
		shape.winding = NON_ZERO;
		for (g in metrics.glyphs) {
			var data = Font.getFont(g.format.font).data;
			if (data == null)
				continue;
			var glyph = data.getGlyph(g.glyphId);
			if (glyph == null)
				continue;
			var scale = g.format.size / data.unitsPerEm;
			glyph.toXFLShape(shape, fillStyleOf.get(g.format), scale, g.x, g.y);
		}

		if (textField.matrix != null)
			shape.matrix = textField.matrix.copy();
		if (textField.colorTransform != null)
			shape.colorTransform = textField.colorTransform.copy();
		if (textField.filters != null)
			shape.filters = textField.filters.copy();

		return shape;
	}
}
