package xfl.core;

import xfl.core.Types;

// @:autoBuild(xfl.macros.EntityMacro.build())
class Entity {
	private var _parent:Entity;
	private var _document:Document;

	public var parent(get, never):Entity;
	public var document(get, never):Document;

	public function new(parent:Entity = null) {
		_parent = parent;
	}

	public function get_parent():Entity {
		return _parent;
	}

	public function get_document():Document {
		if (_document == null) {
			_document = _parent != null ? _parent.document : null;
		}
		return _document;
	}

	public function toJSON() {
		return null;
	}
}
