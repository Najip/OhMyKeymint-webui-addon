#!/bin/sh
# Fixture tests for module/sbhide_lkm.sh: under the test fixtures (OMK_TEST_ADB set) every
# kernel action is a no-op, so the suite never tries to touch /proc/modules or insmod.
cd "$(dirname "$0")/.."
S="module/sbhide_lkm.sh"
fail=0
chk() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fail=1; fi; }

export OMK_TEST_ADB=/tmp/sbhide_lkm_test

chk "load is a no-op under test"   '[ "$(sh "$S" load 10497 | sed -n "s/^LKM_STATE=//p")" = test-skip ]'
chk "load all is a no-op"          '[ "$(sh "$S" load all | sed -n "s/^LKM_STATE=//p")" = test-skip ]'
chk "unload is a no-op under test" '[ "$(sh "$S" unload | sed -n "s/^LKM_STATE=//p")" = test-skip ]'
chk "status under test"            '[ "$(sh "$S" status | sed -n "s/^LKM_STATE=//p")" = test ]'
chk "kmi prints a line or empty"   'sh "$S" kmi >/dev/null 2>&1'
chk "usage exit 2"                 'sh "$S" bogus >/dev/null 2>&1; [ $? = 2 ]'

[ "$fail" = 0 ] && echo "sbhide_lkm.test.sh: all ok" || echo "sbhide_lkm.test.sh: FAILURES"
exit $fail
