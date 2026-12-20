#!/bin/sh
set -eu

# Flutter 3.29 probes absent keys with plutil -extract. Xcode 27 treats
# those diagnostics as errors. Supply the debug service once, before signing.
case "${FLUTTER_BUILD_MODE:-$CONFIGURATION}" in
  Debug|debug|Profile|profile)
    if [ "${DISABLE_PORT_PUBLICATION:-NO}" != YES ]; then
      plist="$TARGET_BUILD_DIR/$INFOPLIST_PATH"
      plutil -replace NSBonjourServices -json '["_dartVmService._tcp"]' "$plist"
      plutil -replace NSLocalNetworkUsageDescription -string '允许本机 Flutter 工具连接随用进行调试。' "$plist"
      export DISABLE_PORT_PUBLICATION=YES
    fi
    ;;
esac

exec /bin/sh "$FLUTTER_ROOT/packages/flutter_tools/bin/xcode_backend.sh" embed_and_thin
