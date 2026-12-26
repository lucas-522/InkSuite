.PHONY: setup build test smoke package dmg
setup:
	bash scripts/setup.sh
build:
	bash scripts/build.sh
test:
	bash scripts/test.sh
smoke:
	bash scripts/smoke.sh
package: build smoke
	ditto -c -k --keepParent --norsrc "$${INK_BUILD_DIR:-dist/InkSuite}" "$${INK_ARTIFACT_DIR:-dist}/InkSuite-macOS.zip"
dmg: build
	bash scripts/dmg.sh
