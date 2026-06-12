package xfl.core;

import xfl.core.Types;

class FillStyle extends Style {
	public var fill:Fill;

	public function new(fill:Fill = null) {
		this.fill = fill != null ? fill : new SolidFill();
	}

	public function copy() {
		return new FillStyle(fill.copy());
	}

	public function toJSON() {
		return {
			fill: fill,
		};
	}
}
