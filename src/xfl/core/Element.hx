package xfl.core;

import xfl.core.Types;

class Element extends Entity {
	public var _type:ElementType = UNKNOWN;
	public var matrix:Matrix = new Matrix();
	public var origin:Point = new Point();
	public var filters:Array<Filter> = [];
	public var colorTransform:ColorTransform = new ColorTransform();
	public var frame(get, never):Frame;

	public function new(type:ElementType, parent:Entity = null) {
		Utils.assert(type != null);
		_type = type;
		super(parent);
	}

	private function get_frame():Frame {
		return cast this._parent;
	}

	public override function toJSON() {
		return Utils.merge(super.toJSON(), {
			_type: _type,
			matrix: matrix,
			origin: origin,
			filters: filters,
			colorTransform: colorTransform,
		});
	}
}
