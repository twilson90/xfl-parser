package xfl.core;

import xfl.core.Types;

class FillStyle {
	public var fill:Fill = new SolidFill();

	public function new() {}

	public function toJSON() {
		return {
			fill: fill,
		};
	}
}
