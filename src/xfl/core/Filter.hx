package xfl.core;

import xfl.core.Types;
import haxe.ds.StringMap;

class Filter extends Entity {
	public var _type:FilterType = UNKNOWN;
	public var params:StringMap<Dynamic> = new StringMap<Dynamic>();

	static public var pool:Pool<Filter> = new Pool<Filter>(() -> new Filter(), (f) -> f.identity());

	public function new(type:FilterType = UNKNOWN) {
		_type = type;
		super();
	}

	public function identity() {
		_type = UNKNOWN;
		params.clear();
		return this;
	}

	public override function toJSON() {
		return Utils.merge(super.toJSON(), {
			_type: _type,
			params: params,
		});
	}

	public static function lerpFilters(f1:Array<Filter>, f2:Array<Filter>, t:Float):Array<Filter> {
		var newFilters:Array<Filter> = [];
		var used = new Map<Filter, Bool>();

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
			newFilters.push(lerpParams(params1, params2, t, a._type));
		}

		// remaining
		for (b in f2) {
			if (used.exists(b))
				continue;

			newFilters.push(lerpParams(null, b.params, t, b._type));
		}
		return newFilters;
	}

	public static function lerpParams(params1:Map<String, Dynamic>, params2:Map<String, Dynamic>, t:Float, filterType:FilterType):Filter {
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

		var newFilter = new Filter(filterType);

		for (key in allParams.keys()) {
			var value1:Dynamic = params1 != null ? params1.get(key) : null;
			var value2:Dynamic = params2 != null ? params2.get(key) : null;
			if (value1 == null && value2 == null)
				throw "Filter parameter " + key + " is not set in both filters";
			if (value1 == null)
				value1 = getDefaultFilterValue(key, value2);
			if (value2 == null)
				value2 = getDefaultFilterValue(key, value1);
			var lerpValue = Utils.lerp(value1, value2, t);
			newFilter.params.set(key, lerpValue);
		}

		return newFilter;
	}

	public static function getDefaultFilterValue(key:String, defaultValue:Dynamic):Dynamic {
		switch (key) {
			case "blurX", "blurY", "strength", "distance":
				return 0;
			default:
				return defaultValue;
		}
	}
}
