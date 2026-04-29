package;

import xfl.XFLDocument;

class TestExport {
	static function main() {
		var args = Sys.args();
		var xflPath = args[0];
		var document = new XFLDocument(xflPath);
		document.parse();
		// document.recover(true);
		document.export({
			svg: {basePath: "./export"},
			json: true,
		});
	}
}
