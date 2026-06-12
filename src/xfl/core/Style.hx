package xfl.core;

class Style {
	public var hash(get, never):String;

	private var _hash:String;

	function get_hash():String {
		if (_hash == null) {
			_hash = Utils.hash(this);
		}
		return _hash;
	}
}
