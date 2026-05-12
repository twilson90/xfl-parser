package xfl.core;

import xfl.core.Types;

class Edge {
	public var fillStyle0:Int = -1;
	public var fillStyle1:Int = -1;
	public var strokeStyle:Int = -1;
	public var edges:Array<EdgeType> = [];
	public var hasFillStyle0(get, never):Bool;
	public var hasFillStyle1(get, never):Bool;
	public var hasStrokeStyle(get, never):Bool;

	public function new() {}

	private function get_hasFillStyle0():Bool {
		return fillStyle0 != -1;
	}

	private function get_hasFillStyle1():Bool {
		return fillStyle1 != -1;
	}

	private function get_hasStrokeStyle():Bool {
		return strokeStyle != -1;
	}

	public function reverse() {
		edges.reverse();
		for (i in 0...edges.length) {
			edges[i] = switch (edges[i]) {
				case LINE(x0, y0, x1, y1):
					LINE(x1, y1, x0, y0);
				case CURVE(x0, y0, x1, y1, x2, y2):
					CURVE(x2, y2, x1, y1, x0, y0);
			}
		}
	}

	public function toJSON() {
		return {
			fillStyle0: fillStyle0,
			fillStyle1: fillStyle1,
			strokeStyle: strokeStyle,
			edges: Utils.encodeEnumArray(cast edges),
		};
	}
}
