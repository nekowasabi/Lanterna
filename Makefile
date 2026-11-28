# Why: one `make` rebuilds the dev app, resets its Accessibility and Input Monitoring grants, and
#      relaunches it until the grant is in place.
.PHONY: all
all:
	./scripts/dev-relaunch.sh
