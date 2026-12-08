#!/bin/sh
# Fixture tests for module/sbhide_sys.sh: under the test fixtures (OMK_TEST_ADB set) the system-side
# levers (feature mask / HAL stop) are no-ops, so the suite never bind-mounts or stops a service.
cd "$(dirname "$0")/.."
S="module/sbhide_sys.sh"
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }

export OMK_TEST_ADB=/tmp/sbhide_sys_test

chk "masks no-op under test"    'sh "$S" masks >/dev/null 2>&1; [ $? = 0 ]'
chk "killhal no-op under test"  'sh "$S" killhal >/dev/null 2>&1; [ $? = 0 ]'
chk "starthal no-op under test" 'sh "$S" starthal >/dev/null 2>&1; [ $? = 0 ]'
chk "status under test"         '[ "$(sh "$S" status | sed -n "s/^SYS_PM=//p")" = test ]'
chk "usage exit 2"              'sh "$S" bogus >/dev/null 2>&1; [ $? = 2 ]'

[ "$fail" = 0 ] && echo "sbhide_sys.test.sh: all ok" || echo "sbhide_sys.test.sh: FAILURES"
exit $fail
