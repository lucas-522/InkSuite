.PHONY: setup build test smoke package
setup:
	bash scripts/setup.sh
build:
	bash scripts/build.sh
test:
	bash scripts/test.sh
smoke:
	bash scripts/smoke.sh
package: build smoke
	ditto -c -k --keepParent --norsrc dist/InkSuite dist/InkSuite-macOS.zip
