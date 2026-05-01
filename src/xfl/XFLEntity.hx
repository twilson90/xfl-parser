package xfl;

class XFLEntity {
	private var _parent:XFLEntity;
	private var _document:XFLDocument;

	public var parent(get, never):XFLEntity;
	public var document(get, never):XFLDocument;

	public function new() {}

	public function get_parent():XFLEntity {
		return _parent;
	}

	public function get_document():XFLDocument {
		if (_document == null)
			_document = _parent != null ? _parent.document : null;
		return _document;
	}

	public function toJSON() {
		return null;
	}
}
