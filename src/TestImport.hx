package;

import xfl.XFLDocument;

class TestImport {
	static function main() {
		var document = new XFLDocument("./export/document.json");
		trace(document);
	}
}
