package;

import xfl.core.Document;

class TestImport {
	static function main() {
		var document = Document.fromFile("C:/Projects/xfl-parser/out/document.json");
		trace(document);
	}
}
