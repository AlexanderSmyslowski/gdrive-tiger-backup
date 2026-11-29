APP_DIR := /Applications/GDrive Backup Tiger.app
PROGRESS_SUPPORT_SOURCE := macos/GDriveBackupTiger/BackupProgressSupport.m
APPEARANCE_SOURCE := macos/GDriveBackupTiger/AppearanceSupport.m
APP_SOURCES := \
	macos/GDriveBackupTiger/main.m \
	macos/GDriveBackupTiger/ConfigSupport.m \
	macos/GDriveBackupTiger/ProfileSupport.m \
	macos/GDriveBackupTiger/BackupStatusSupport.m \
	$(PROGRESS_SUPPORT_SOURCE) \
	macos/GDriveBackupTiger/NotificationSupport.m \
	macos/GDriveBackupTiger/SetupHealthSupport.m \
	macos/GDriveBackupTiger/RestoreSupport.m \
	macos/GDriveBackupTiger/RestoreBrowserView.m \
	macos/GDriveBackupTiger/DiagnosticsSupport.m \
	macos/GDriveBackupTiger/DiagnosticsView.m \
	macos/GDriveBackupTiger/UpdateSupport.m \
	macos/GDriveBackupTiger/NetworkMountSupport.m \
	macos/GDriveBackupTiger/Localization.m \
	$(APPEARANCE_SOURCE)
OBJC_FLAGS := -fobjc-arc -Wall -Wextra -Werror
MACOS_DEPLOYMENT_TARGET ?= 13.0
APP_ARCH_FLAGS ?= -arch arm64 -arch x86_64
APP_OBJC_FLAGS := $(OBJC_FLAGS) -mmacosx-version-min=$(MACOS_DEPLOYMENT_TARGET) $(APP_ARCH_FLAGS)
USER_NOTIFICATIONS_FRAMEWORK := -framework UserNotifications -framework Security \
	-framework NetFS
NETWORK_MOUNT_SOURCE := macos/GDriveBackupTiger/NetworkMountSupport.m
.DEFAULT_GOAL := test-adhoc

.PHONY: build install dry-run pkg test clean test-test-application-support

test-test-application-support:
	@set -e; TEST_APPLICATION_SUPPORT_TEST_BIN="$$(/usr/bin/mktemp "$${TMPDIR:-/tmp}/gdrive-test-application-support.XXXXXX")"; \
		clang $(OBJC_FLAGS) -framework Cocoa -I tests \
			tests/test-application-support-test.m -o "$$TEST_APPLICATION_SUPPORT_TEST_BIN"; \
		RESULT=0; "$$TEST_APPLICATION_SUPPORT_TEST_BIN" || RESULT=$$?; \
		./scripts/trash-path.sh "$$TEST_APPLICATION_SUPPORT_TEST_BIN"; exit "$$RESULT"

test-adhoc:
	@set -e; TEST_BIN="$$(mktemp "$${TMPDIR:-/tmp}/gdrive-adhoc-test.XXXXXX")"; \
		clang $(OBJC_FLAGS) -framework Cocoa $(USER_NOTIFICATIONS_FRAMEWORK) -I macos/GDriveBackupTiger \
			tests/adhoc-ui-test.m $(filter-out macos/GDriveBackupTiger/main.m,$(APP_SOURCES)) -o "$$TEST_BIN"; \
		RESULT=0; "$$TEST_BIN" || RESULT=$$?; \
		./scripts/trash-path.sh "$$TEST_BIN"; exit "$$RESULT"

build:
	mkdir -p "$(APP_DIR)/Contents/MacOS" "$(APP_DIR)/Contents/Resources"
	install -m 644 macos/GDriveBackupTiger/Info.plist "$(APP_DIR)/Contents/Info.plist"
	clang $(APP_OBJC_FLAGS) -framework Cocoa $(USER_NOTIFICATIONS_FRAMEWORK) $(APP_SOURCES) -o "$(APP_DIR)/Contents/MacOS/GDriveBackupTiger"
	@set -e; ICON_WORK="$$(/usr/bin/mktemp -d "$${TMPDIR:-/tmp}/gdrive-tiger-icon.XXXXXX")"; \
		clang $(OBJC_FLAGS) -framework Cocoa macos/GDriveBackupTiger/IconGenerator.m -o "$$ICON_WORK/IconGenerator"; \
		"$$ICON_WORK/IconGenerator" "$$ICON_WORK/Assets.xcassets/AppIcon.appiconset"; \
		install -m 644 macos/GDriveBackupTiger/AppIcon.appiconset/Contents.json \
			"$$ICON_WORK/Assets.xcassets/AppIcon.appiconset/Contents.json"; \
		xcrun actool "$$ICON_WORK/Assets.xcassets" \
			--compile "$(APP_DIR)/Contents/Resources" \
			--platform macosx \
			--minimum-deployment-target "$(MACOS_DEPLOYMENT_TARGET)" \
			--app-icon AppIcon \
			--output-partial-info-plist "$$ICON_WORK/AppIcon-partial.plist"; \
		test -s "$(APP_DIR)/Contents/Resources/AppIcon.icns"; \
		test -s "$(APP_DIR)/Contents/Resources/Assets.car"; \
		./scripts/trash-path.sh "$$ICON_WORK"
	xattr -cr "$(APP_DIR)"
	# Restricted notification entitlements require an Apple-issued signing
	# identity. Embedding one in an ad-hoc signature passes codesign verification
	# but macOS rejects the app at exec time.
	# A local signing identity, when present, keeps the Keychain and privacy
	# grants across rebuilds; without one the build falls back to ad-hoc.
	codesign --force --deep --sign "$$(./scripts/local-signing-identity.sh resolve)" "$(APP_DIR)"

install:
	./install.sh

dry-run:
	/usr/local/bin/backup-google-drive.sh --dry-run

pkg:
	./packaging/build-pkg.sh

test: test-retry-countdown test-native-scheduled-backup
	$(MAKE) test-adhoc
	bash tests/adhoc-target-test.sh
	bash tests/app-launch-status-test.sh
	bash tests/app-trash-mode-test.sh
	bash tests/local-signing-identity-test.sh
	bash tests/backup-control-test.sh
	bash tests/backup-profile-test.sh
	bash tests/backup-encryption-test.sh
	bash tests/backup-outcome-test.sh
	bash tests/backup-versioning-test.sh
	bash tests/backup-robustness-test.sh
	bash tests/backup-security-hardening-test.sh
	bash tests/platform-time-test.sh
	bash tests/platform-contract-test.sh
	bash tests/status-output-test.sh
	bash tests/linux-install-test.sh
	bash tests/linux-schedule-test.sh
	bash tests/linux-connect-test.sh
	bash tests/linux-omarchy-menu-test.sh
	bash tests/linux-archive-test.sh
	bash tests/linux-aur-test.sh
	bash tests/linux-nas-safety-test.sh
	bash tests/platform-linux-test.sh
	bash tests/nas-name-codec-integration-test.sh
	bash tests/encryption-ui-test.sh
	bash tests/test-harness-safety-test.sh
	bash tests/launch-agent-safety-test.sh
	bash tests/release-metadata-test.sh
	bash tests/release-workflow-test.sh
	bash tests/package-entitlement-safety-test.sh
	bash tests/app-build-artifacts-test.sh
	bash tests/update-flow-safety-test.sh
	$(MAKE) test-native

test-native: test-test-application-support
	@set -e; RUN_STATE_TEST_BIN="$$(/usr/bin/mktemp "$${TMPDIR:-/tmp}/gdrive-run-state-test.XXXXXX")"; \
		clang $(OBJC_FLAGS) -framework Cocoa $(USER_NOTIFICATIONS_FRAMEWORK) -I macos/GDriveBackupTiger \
			tests/run-state-ui-test.m macos/GDriveBackupTiger/ConfigSupport.m $(NETWORK_MOUNT_SOURCE) \
			macos/GDriveBackupTiger/ProfileSupport.m \
			macos/GDriveBackupTiger/BackupStatusSupport.m $(PROGRESS_SUPPORT_SOURCE) \
			macos/GDriveBackupTiger/NotificationSupport.m \
			macos/GDriveBackupTiger/SetupHealthSupport.m \
			macos/GDriveBackupTiger/RestoreSupport.m macos/GDriveBackupTiger/RestoreBrowserView.m \
			macos/GDriveBackupTiger/DiagnosticsSupport.m macos/GDriveBackupTiger/DiagnosticsView.m \
			macos/GDriveBackupTiger/UpdateSupport.m \
			macos/GDriveBackupTiger/Localization.m $(APPEARANCE_SOURCE) -o "$$RUN_STATE_TEST_BIN"; \
		"$$RUN_STATE_TEST_BIN"; \
		./scripts/trash-path.sh "$$RUN_STATE_TEST_BIN"
	@set -e; ACCESSIBILITY_TEST_BIN="$$(/usr/bin/mktemp "$${TMPDIR:-/tmp}/gdrive-accessibility-test.XXXXXX")"; \
		clang $(OBJC_FLAGS) -framework Cocoa $(USER_NOTIFICATIONS_FRAMEWORK) -I macos/GDriveBackupTiger \
			tests/tiger-accessibility-test.m macos/GDriveBackupTiger/ConfigSupport.m $(NETWORK_MOUNT_SOURCE) \
			macos/GDriveBackupTiger/ProfileSupport.m \
			macos/GDriveBackupTiger/BackupStatusSupport.m $(PROGRESS_SUPPORT_SOURCE) \
			macos/GDriveBackupTiger/NotificationSupport.m \
			macos/GDriveBackupTiger/SetupHealthSupport.m \
			macos/GDriveBackupTiger/RestoreSupport.m macos/GDriveBackupTiger/RestoreBrowserView.m \
			macos/GDriveBackupTiger/DiagnosticsSupport.m macos/GDriveBackupTiger/DiagnosticsView.m \
			macos/GDriveBackupTiger/UpdateSupport.m \
			macos/GDriveBackupTiger/Localization.m $(APPEARANCE_SOURCE) -o "$$ACCESSIBILITY_TEST_BIN"; \
		"$$ACCESSIBILITY_TEST_BIN"; \
		./scripts/trash-path.sh "$$ACCESSIBILITY_TEST_BIN"
	@set -e; STATUS_SUPPORT_TEST_BIN="$$(/usr/bin/mktemp "$${TMPDIR:-/tmp}/gdrive-status-support-test.XXXXXX")"; \
		clang $(OBJC_FLAGS) -framework Foundation -I macos/GDriveBackupTiger \
			tests/status-support-test.m macos/GDriveBackupTiger/ConfigSupport.m \
			macos/GDriveBackupTiger/BackupStatusSupport.m \
			-o "$$STATUS_SUPPORT_TEST_BIN"; \
		"$$STATUS_SUPPORT_TEST_BIN"; \
		./scripts/trash-path.sh "$$STATUS_SUPPORT_TEST_BIN"
	@set -e; NOTIFICATION_SUPPORT_TEST_BIN="$$(/usr/bin/mktemp "$${TMPDIR:-/tmp}/gdrive-notification-support-test.XXXXXX")"; \
		clang $(OBJC_FLAGS) -framework Foundation -I macos/GDriveBackupTiger \
			tests/notification-support-test.m macos/GDriveBackupTiger/NotificationSupport.m \
			-o "$$NOTIFICATION_SUPPORT_TEST_BIN"; \
		"$$NOTIFICATION_SUPPORT_TEST_BIN"; \
		./scripts/trash-path.sh "$$NOTIFICATION_SUPPORT_TEST_BIN"
	@set -e; AUTOMATIC_RETRY_TEST_BIN="$$(/usr/bin/mktemp "$${TMPDIR:-/tmp}/gdrive-automatic-retry-test.XXXXXX")"; \
		clang $(OBJC_FLAGS) -framework Foundation -I macos/GDriveBackupTiger \
			tests/automatic-retry-support-test.m macos/GDriveBackupTiger/NotificationSupport.m \
			-o "$$AUTOMATIC_RETRY_TEST_BIN"; \
		"$$AUTOMATIC_RETRY_TEST_BIN"; \
		./scripts/trash-path.sh "$$AUTOMATIC_RETRY_TEST_BIN"
	@set -e; PROGRESS_SUPPORT_TEST_BIN="$$(/usr/bin/mktemp "$${TMPDIR:-/tmp}/gdrive-progress-support-test.XXXXXX")"; \
		PROGRESS_SUPPORT_TEST_DIR="$$(/usr/bin/mktemp -d "$${TMPDIR:-/tmp}/gdrive-progress-support-fixtures.XXXXXX")"; \
		COMPILE_STATUS=0; clang $(OBJC_FLAGS) -framework Foundation -I macos/GDriveBackupTiger \
			tests/progress-support-test.m macos/GDriveBackupTiger/BackupProgressSupport.m \
			-o "$$PROGRESS_SUPPORT_TEST_BIN" || COMPILE_STATUS=$$?; \
		TEST_STATUS="$$COMPILE_STATUS"; \
		if [ "$$COMPILE_STATUS" -eq 0 ]; then \
			GDRIVE_PROGRESS_TEST_DIR="$$PROGRESS_SUPPORT_TEST_DIR" \
				"$$PROGRESS_SUPPORT_TEST_BIN" || TEST_STATUS=$$?; \
		fi; \
		./scripts/trash-path.sh "$$PROGRESS_SUPPORT_TEST_BIN" \
			"$$PROGRESS_SUPPORT_TEST_DIR"; \
		exit "$$TEST_STATUS"
	@set -e; NOTIFICATION_INTEGRATION_TEST_BIN="$$(/usr/bin/mktemp "$${TMPDIR:-/tmp}/gdrive-notification-integration-test.XXXXXX")"; \
		clang $(OBJC_FLAGS) -framework Cocoa $(USER_NOTIFICATIONS_FRAMEWORK) -I macos/GDriveBackupTiger \
			tests/notification-integration-test.m macos/GDriveBackupTiger/ConfigSupport.m $(NETWORK_MOUNT_SOURCE) \
			macos/GDriveBackupTiger/ProfileSupport.m \
			macos/GDriveBackupTiger/BackupStatusSupport.m $(PROGRESS_SUPPORT_SOURCE) \
			macos/GDriveBackupTiger/NotificationSupport.m \
			macos/GDriveBackupTiger/SetupHealthSupport.m macos/GDriveBackupTiger/RestoreSupport.m \
			macos/GDriveBackupTiger/RestoreBrowserView.m macos/GDriveBackupTiger/DiagnosticsSupport.m \
			macos/GDriveBackupTiger/DiagnosticsView.m macos/GDriveBackupTiger/UpdateSupport.m \
			macos/GDriveBackupTiger/Localization.m $(APPEARANCE_SOURCE) -o "$$NOTIFICATION_INTEGRATION_TEST_BIN"; \
		"$$NOTIFICATION_INTEGRATION_TEST_BIN"; \
		./scripts/trash-path.sh "$$NOTIFICATION_INTEGRATION_TEST_BIN"
	@set -e; PROFILE_SUPPORT_TEST_BIN="$$(/usr/bin/mktemp "$${TMPDIR:-/tmp}/gdrive-profile-support-test.XXXXXX")"; \
		clang $(OBJC_FLAGS) -framework Foundation -I macos/GDriveBackupTiger \
			tests/profile-support-test.m macos/GDriveBackupTiger/ConfigSupport.m \
			macos/GDriveBackupTiger/ProfileSupport.m -o "$$PROFILE_SUPPORT_TEST_BIN"; \
		"$$PROFILE_SUPPORT_TEST_BIN"; \
		./scripts/trash-path.sh "$$PROFILE_SUPPORT_TEST_BIN"
	@set -e; SETUP_HEALTH_TEST_BIN="$$(/usr/bin/mktemp "$${TMPDIR:-/tmp}/gdrive-setup-health-test.XXXXXX")"; \
		clang $(OBJC_FLAGS) -framework Foundation -I macos/GDriveBackupTiger \
			tests/setup-health-test.m macos/GDriveBackupTiger/SetupHealthSupport.m \
			-o "$$SETUP_HEALTH_TEST_BIN"; \
		"$$SETUP_HEALTH_TEST_BIN"; \
		./scripts/trash-path.sh "$$SETUP_HEALTH_TEST_BIN"
	@set -e; RESTORE_SUPPORT_TEST_BIN="$$(/usr/bin/mktemp "$${TMPDIR:-/tmp}/gdrive-restore-support-test.XXXXXX")"; \
		clang $(OBJC_FLAGS) -framework Foundation -I macos/GDriveBackupTiger \
			tests/restore-support-test.m macos/GDriveBackupTiger/RestoreSupport.m \
			-o "$$RESTORE_SUPPORT_TEST_BIN"; \
		"$$RESTORE_SUPPORT_TEST_BIN"; \
		./scripts/trash-path.sh "$$RESTORE_SUPPORT_TEST_BIN"
	@set -e; CRYPT_RESTORE_SUPPORT_TEST_BIN="$$(/usr/bin/mktemp "$${TMPDIR:-/tmp}/gdrive-crypt-restore-support-test.XXXXXX")"; \
		clang $(OBJC_FLAGS) -framework Foundation -I macos/GDriveBackupTiger \
			tests/crypt-restore-support-test.m macos/GDriveBackupTiger/RestoreSupport.m \
			-o "$$CRYPT_RESTORE_SUPPORT_TEST_BIN"; \
		"$$CRYPT_RESTORE_SUPPORT_TEST_BIN"; \
		./scripts/trash-path.sh "$$CRYPT_RESTORE_SUPPORT_TEST_BIN"
	@set -e; RESTORE_UI_TEST_BIN="$$(/usr/bin/mktemp "$${TMPDIR:-/tmp}/gdrive-restore-ui-test.XXXXXX")"; \
		clang $(OBJC_FLAGS) -framework Cocoa $(USER_NOTIFICATIONS_FRAMEWORK) -I macos/GDriveBackupTiger \
			tests/restore-ui-test.m macos/GDriveBackupTiger/RestoreBrowserView.m \
			macos/GDriveBackupTiger/ConfigSupport.m macos/GDriveBackupTiger/Localization.m $(APPEARANCE_SOURCE) \
			-o "$$RESTORE_UI_TEST_BIN"; \
		"$$RESTORE_UI_TEST_BIN"; \
		./scripts/trash-path.sh "$$RESTORE_UI_TEST_BIN"
	@set -e; DIAGNOSTICS_SUPPORT_TEST_BIN="$$(/usr/bin/mktemp "$${TMPDIR:-/tmp}/gdrive-diagnostics-support-test.XXXXXX")"; \
		clang $(OBJC_FLAGS) -framework Foundation -I macos/GDriveBackupTiger \
			tests/diagnostics-support-test.m macos/GDriveBackupTiger/DiagnosticsSupport.m \
			-o "$$DIAGNOSTICS_SUPPORT_TEST_BIN"; \
		"$$DIAGNOSTICS_SUPPORT_TEST_BIN"; \
		./scripts/trash-path.sh "$$DIAGNOSTICS_SUPPORT_TEST_BIN"
	@set -e; UPDATE_SUPPORT_TEST_BIN="$$(/usr/bin/mktemp "$${TMPDIR:-/tmp}/gdrive-update-support-test.XXXXXX")"; \
		clang $(OBJC_FLAGS) -framework Foundation -I macos/GDriveBackupTiger \
			tests/update-support-test.m macos/GDriveBackupTiger/UpdateSupport.m \
			-o "$$UPDATE_SUPPORT_TEST_BIN"; \
		"$$UPDATE_SUPPORT_TEST_BIN"; \
		./scripts/trash-path.sh "$$UPDATE_SUPPORT_TEST_BIN"
	@set -e; DIAGNOSTICS_UI_TEST_BIN="$$(/usr/bin/mktemp "$${TMPDIR:-/tmp}/gdrive-diagnostics-ui-test.XXXXXX")"; \
		clang $(OBJC_FLAGS) -framework Cocoa $(USER_NOTIFICATIONS_FRAMEWORK) -I macos/GDriveBackupTiger \
			tests/diagnostics-ui-test.m macos/GDriveBackupTiger/DiagnosticsView.m \
			macos/GDriveBackupTiger/ConfigSupport.m macos/GDriveBackupTiger/Localization.m $(APPEARANCE_SOURCE) \
			-o "$$DIAGNOSTICS_UI_TEST_BIN"; \
		"$$DIAGNOSTICS_UI_TEST_BIN"; \
		./scripts/trash-path.sh "$$DIAGNOSTICS_UI_TEST_BIN"
	@set -e; DIAGNOSTICS_INTEGRATION_TEST_BIN="$$(/usr/bin/mktemp "$${TMPDIR:-/tmp}/gdrive-diagnostics-integration-test.XXXXXX")"; \
		clang $(OBJC_FLAGS) -framework Cocoa $(USER_NOTIFICATIONS_FRAMEWORK) -I macos/GDriveBackupTiger \
			tests/diagnostics-integration-test.m macos/GDriveBackupTiger/ConfigSupport.m $(NETWORK_MOUNT_SOURCE) \
			macos/GDriveBackupTiger/ProfileSupport.m \
			macos/GDriveBackupTiger/BackupStatusSupport.m $(PROGRESS_SUPPORT_SOURCE) \
			macos/GDriveBackupTiger/NotificationSupport.m \
			macos/GDriveBackupTiger/SetupHealthSupport.m \
			macos/GDriveBackupTiger/RestoreSupport.m macos/GDriveBackupTiger/RestoreBrowserView.m \
			macos/GDriveBackupTiger/DiagnosticsSupport.m macos/GDriveBackupTiger/DiagnosticsView.m \
			macos/GDriveBackupTiger/UpdateSupport.m \
			macos/GDriveBackupTiger/Localization.m $(APPEARANCE_SOURCE) -o "$$DIAGNOSTICS_INTEGRATION_TEST_BIN"; \
		"$$DIAGNOSTICS_INTEGRATION_TEST_BIN"; \
		./scripts/trash-path.sh "$$DIAGNOSTICS_INTEGRATION_TEST_BIN"
	@set -e; SETUP_HEALTH_UI_TEST_BIN="$$(/usr/bin/mktemp "$${TMPDIR:-/tmp}/gdrive-setup-health-ui-test.XXXXXX")"; \
		clang $(OBJC_FLAGS) -framework Cocoa $(USER_NOTIFICATIONS_FRAMEWORK) -I macos/GDriveBackupTiger \
			tests/setup-health-ui-test.m macos/GDriveBackupTiger/ConfigSupport.m $(NETWORK_MOUNT_SOURCE) \
			macos/GDriveBackupTiger/ProfileSupport.m \
			macos/GDriveBackupTiger/BackupStatusSupport.m $(PROGRESS_SUPPORT_SOURCE) \
			macos/GDriveBackupTiger/NotificationSupport.m \
			macos/GDriveBackupTiger/SetupHealthSupport.m \
			macos/GDriveBackupTiger/RestoreSupport.m macos/GDriveBackupTiger/RestoreBrowserView.m \
			macos/GDriveBackupTiger/DiagnosticsSupport.m macos/GDriveBackupTiger/DiagnosticsView.m \
			macos/GDriveBackupTiger/UpdateSupport.m \
			macos/GDriveBackupTiger/Localization.m $(APPEARANCE_SOURCE) -o "$$SETUP_HEALTH_UI_TEST_BIN"; \
		"$$SETUP_HEALTH_UI_TEST_BIN"; \
		./scripts/trash-path.sh "$$SETUP_HEALTH_UI_TEST_BIN"
	@set -e; OVERVIEW_UI_TEST_BIN="$$(/usr/bin/mktemp "$${TMPDIR:-/tmp}/gdrive-overview-ui-test.XXXXXX")"; \
		clang $(OBJC_FLAGS) -framework Cocoa $(USER_NOTIFICATIONS_FRAMEWORK) -I macos/GDriveBackupTiger \
			tests/overview-ui-test.m macos/GDriveBackupTiger/ConfigSupport.m $(NETWORK_MOUNT_SOURCE) \
			macos/GDriveBackupTiger/ProfileSupport.m \
			macos/GDriveBackupTiger/BackupStatusSupport.m $(PROGRESS_SUPPORT_SOURCE) \
			macos/GDriveBackupTiger/NotificationSupport.m \
			macos/GDriveBackupTiger/SetupHealthSupport.m \
			macos/GDriveBackupTiger/RestoreSupport.m macos/GDriveBackupTiger/RestoreBrowserView.m \
			macos/GDriveBackupTiger/DiagnosticsSupport.m macos/GDriveBackupTiger/DiagnosticsView.m \
			macos/GDriveBackupTiger/UpdateSupport.m \
			macos/GDriveBackupTiger/Localization.m $(APPEARANCE_SOURCE) \
			-o "$$OVERVIEW_UI_TEST_BIN"; \
		"$$OVERVIEW_UI_TEST_BIN"; \
		./scripts/trash-path.sh "$$OVERVIEW_UI_TEST_BIN"
	@set -e; SETUP_SAFETY_TEST_BIN="$$(/usr/bin/mktemp "$${TMPDIR:-/tmp}/gdrive-setup-safety-test.XXXXXX")"; \
		clang $(OBJC_FLAGS) -framework Cocoa $(USER_NOTIFICATIONS_FRAMEWORK) -I macos/GDriveBackupTiger \
			tests/setup-safety-test.m macos/GDriveBackupTiger/ConfigSupport.m $(NETWORK_MOUNT_SOURCE) \
			macos/GDriveBackupTiger/ProfileSupport.m \
			macos/GDriveBackupTiger/BackupStatusSupport.m $(PROGRESS_SUPPORT_SOURCE) \
			macos/GDriveBackupTiger/NotificationSupport.m \
			macos/GDriveBackupTiger/SetupHealthSupport.m \
			macos/GDriveBackupTiger/RestoreSupport.m macos/GDriveBackupTiger/RestoreBrowserView.m \
			macos/GDriveBackupTiger/DiagnosticsSupport.m macos/GDriveBackupTiger/DiagnosticsView.m \
			macos/GDriveBackupTiger/UpdateSupport.m \
			macos/GDriveBackupTiger/Localization.m $(APPEARANCE_SOURCE) \
			-o "$$SETUP_SAFETY_TEST_BIN"; \
		"$$SETUP_SAFETY_TEST_BIN"; \
		./scripts/trash-path.sh "$$SETUP_SAFETY_TEST_BIN"
	@set -e; MOUNT_TRIGGER_TEST_BIN="$$(/usr/bin/mktemp "$${TMPDIR:-/tmp}/gdrive-mount-trigger-test.XXXXXX")"; \
		clang $(OBJC_FLAGS) -framework Cocoa $(USER_NOTIFICATIONS_FRAMEWORK) -I macos/GDriveBackupTiger \
			tests/mount-trigger-test.m macos/GDriveBackupTiger/ConfigSupport.m $(NETWORK_MOUNT_SOURCE) \
			macos/GDriveBackupTiger/ProfileSupport.m \
			macos/GDriveBackupTiger/BackupStatusSupport.m $(PROGRESS_SUPPORT_SOURCE) \
			macos/GDriveBackupTiger/NotificationSupport.m \
			macos/GDriveBackupTiger/SetupHealthSupport.m \
			macos/GDriveBackupTiger/RestoreSupport.m macos/GDriveBackupTiger/RestoreBrowserView.m \
			macos/GDriveBackupTiger/DiagnosticsSupport.m macos/GDriveBackupTiger/DiagnosticsView.m \
			macos/GDriveBackupTiger/UpdateSupport.m \
			macos/GDriveBackupTiger/Localization.m $(APPEARANCE_SOURCE) \
			-o "$$MOUNT_TRIGGER_TEST_BIN"; \
		"$$MOUNT_TRIGGER_TEST_BIN"; \
		./scripts/trash-path.sh "$$MOUNT_TRIGGER_TEST_BIN"
	@set -e; PROFILE_UI_TEST_BIN="$$(/usr/bin/mktemp "$${TMPDIR:-/tmp}/gdrive-profile-ui-test.XXXXXX")"; \
		clang $(OBJC_FLAGS) -framework Cocoa $(USER_NOTIFICATIONS_FRAMEWORK) -I macos/GDriveBackupTiger \
			tests/profile-ui-test.m macos/GDriveBackupTiger/ConfigSupport.m $(NETWORK_MOUNT_SOURCE) \
			macos/GDriveBackupTiger/ProfileSupport.m macos/GDriveBackupTiger/BackupStatusSupport.m \
			$(PROGRESS_SUPPORT_SOURCE) \
			macos/GDriveBackupTiger/NotificationSupport.m \
			macos/GDriveBackupTiger/SetupHealthSupport.m macos/GDriveBackupTiger/RestoreSupport.m \
			macos/GDriveBackupTiger/RestoreBrowserView.m macos/GDriveBackupTiger/DiagnosticsSupport.m \
			macos/GDriveBackupTiger/DiagnosticsView.m macos/GDriveBackupTiger/UpdateSupport.m \
			macos/GDriveBackupTiger/Localization.m $(APPEARANCE_SOURCE) \
			-o "$$PROFILE_UI_TEST_BIN"; \
		"$$PROFILE_UI_TEST_BIN"; \
		./scripts/trash-path.sh "$$PROFILE_UI_TEST_BIN"
	@set -e; UPDATE_UI_TEST_BIN="$$(/usr/bin/mktemp "$${TMPDIR:-/tmp}/gdrive-update-ui-test.XXXXXX")"; \
		clang $(OBJC_FLAGS) -framework Cocoa $(USER_NOTIFICATIONS_FRAMEWORK) -I macos/GDriveBackupTiger \
			tests/update-ui-test.m macos/GDriveBackupTiger/ConfigSupport.m $(NETWORK_MOUNT_SOURCE) \
			macos/GDriveBackupTiger/ProfileSupport.m macos/GDriveBackupTiger/BackupStatusSupport.m \
			$(PROGRESS_SUPPORT_SOURCE) \
			macos/GDriveBackupTiger/NotificationSupport.m \
			macos/GDriveBackupTiger/SetupHealthSupport.m macos/GDriveBackupTiger/RestoreSupport.m \
			macos/GDriveBackupTiger/RestoreBrowserView.m macos/GDriveBackupTiger/DiagnosticsSupport.m \
			macos/GDriveBackupTiger/DiagnosticsView.m macos/GDriveBackupTiger/UpdateSupport.m \
			macos/GDriveBackupTiger/Localization.m $(APPEARANCE_SOURCE) -o "$$UPDATE_UI_TEST_BIN"; \
		"$$UPDATE_UI_TEST_BIN"; \
		./scripts/trash-path.sh "$$UPDATE_UI_TEST_BIN"
	bash tests/trash-path-test.sh
	bash tests/window-behavior-test.sh
	bash tests/setup-window-health-test.sh
	@set -e; CONFIG_TEST_BIN="$$(/usr/bin/mktemp "$${TMPDIR:-/tmp}/gdrive-config-test.XXXXXX")"; \
		clang $(OBJC_FLAGS) -framework Foundation -I macos/GDriveBackupTiger \
			tests/config-support-test.m macos/GDriveBackupTiger/ConfigSupport.m -o "$$CONFIG_TEST_BIN"; \
		"$$CONFIG_TEST_BIN"; \
		./scripts/trash-path.sh "$$CONFIG_TEST_BIN"
	@set -e; NAS_MOUNT_URL_TEST_BIN="$$(/usr/bin/mktemp "$${TMPDIR:-/tmp}/gdrive-nas-mount-url-test.XXXXXX")"; \
		clang $(OBJC_FLAGS) -framework Foundation -I macos/GDriveBackupTiger \
			tests/nas-mount-url-test.m macos/GDriveBackupTiger/ConfigSupport.m \
			-o "$$NAS_MOUNT_URL_TEST_BIN"; \
		"$$NAS_MOUNT_URL_TEST_BIN"; \
		./scripts/trash-path.sh "$$NAS_MOUNT_URL_TEST_BIN"
	@set -e; NETWORK_MOUNT_TEST_BIN="$$(/usr/bin/mktemp "$${TMPDIR:-/tmp}/gdrive-network-mount-test.XXXXXX")"; \
		clang $(OBJC_FLAGS) -framework Foundation -framework Security -framework NetFS \
			-I macos/GDriveBackupTiger tests/network-mount-support-test.m \
			macos/GDriveBackupTiger/NetworkMountSupport.m \
			-o "$$NETWORK_MOUNT_TEST_BIN"; \
		"$$NETWORK_MOUNT_TEST_BIN"; \
		./scripts/trash-path.sh "$$NETWORK_MOUNT_TEST_BIN"
	bash -n bin/backup-google-drive.sh lib/*.sh install.sh packaging/linux/install.sh packaging/linux/drive-backup packaging/build-pkg.sh packaging/verify-pkg.sh packaging/scripts/postinstall scripts/*.sh tests/*.sh
	plutil -lint launchd/com.commcats.gdrivebackup.plist macos/GDriveBackupTiger/Info.plist
	shellcheck -x bin/backup-google-drive.sh lib/*.sh install.sh packaging/linux/install.sh packaging/linux/drive-backup packaging/build-pkg.sh packaging/verify-pkg.sh packaging/scripts/postinstall scripts/*.sh tests/*.sh

clean:
	@for path in build dist; do if [ -e "$$path" ]; then ./scripts/trash-path.sh "$$path"; fi; done

.PHONY: test-retry-countdown
test-retry-countdown:
	@set -e; RETRY_COUNTDOWN_TEST_BIN="$$(/usr/bin/mktemp "$${TMPDIR:-/tmp}/gdrive-retry-countdown-test.XXXXXX")"; \
		clang $(OBJC_FLAGS) -framework Cocoa $(USER_NOTIFICATIONS_FRAMEWORK) -I macos/GDriveBackupTiger \
			tests/retry-countdown-test.m $(filter-out macos/GDriveBackupTiger/main.m,$(APP_SOURCES)) \
			-o "$$RETRY_COUNTDOWN_TEST_BIN"; \
		RESULT=0; "$$RETRY_COUNTDOWN_TEST_BIN" || RESULT=$$?; \
		./scripts/trash-path.sh "$$RETRY_COUNTDOWN_TEST_BIN"; exit "$$RESULT"

.PHONY: test-native-scheduled-backup
test-native-scheduled-backup:
	@set -e; SCHEDULED_TEST_BIN="$$(/usr/bin/mktemp "$${TMPDIR:-/tmp}/gdrive-scheduled-test.XXXXXX")"; \
		clang $(OBJC_FLAGS) -framework Cocoa $(USER_NOTIFICATIONS_FRAMEWORK) -I macos/GDriveBackupTiger \
			tests/native-scheduled-backup-test.m $(filter-out macos/GDriveBackupTiger/main.m,$(APP_SOURCES)) -o "$$SCHEDULED_TEST_BIN"; \
		RESULT=0; "$$SCHEDULED_TEST_BIN" || RESULT=$$?; \
		./scripts/trash-path.sh "$$SCHEDULED_TEST_BIN"; exit "$$RESULT"

# Shared shell behavior only; AppKit and APFS setup remain in the macOS suite.
.PHONY: test-engine-portable
test-engine-portable:
	bash tests/platform-time-test.sh
	bash tests/linux-nas-safety-test.sh
	bash tests/platform-linux-test.sh
	bash tests/backup-versioning-test.sh
	bash tests/backup-outcome-test.sh
	bash tests/backup-robustness-test.sh
	bash tests/backup-security-hardening-test.sh
	bash tests/status-output-test.sh
	bash tests/linux-install-test.sh
	bash tests/linux-schedule-test.sh
	bash tests/linux-connect-test.sh
	bash tests/linux-omarchy-menu-test.sh
	bash tests/linux-archive-test.sh
	bash tests/linux-aur-test.sh

# Offscreen PNGs of the main windows in both looks, for review. Not part of
# `make test`: the pictures depend on the macOS version, fonts and accent.
SNAPSHOT_DIR ?= build/appearance-snapshots
SNAPSHOT_LANGUAGE ?= de
.PHONY: appearance-snapshots
appearance-snapshots:
	@set -e; SNAPSHOT_BIN="$$(/usr/bin/mktemp "$${TMPDIR:-/tmp}/gdrive-appearance-snapshots.XXXXXX")"; \
		clang $(OBJC_FLAGS) -framework Cocoa $(USER_NOTIFICATIONS_FRAMEWORK) -I macos/GDriveBackupTiger \
			tests/appearance-snapshots.m $(filter-out macos/GDriveBackupTiger/main.m,$(APP_SOURCES)) \
			-o "$$SNAPSHOT_BIN"; \
		RESULT=0; SNAPSHOT_LANGUAGE="$(SNAPSHOT_LANGUAGE)" "$$SNAPSHOT_BIN" "$(SNAPSHOT_DIR)" || RESULT=$$?; \
		./scripts/trash-path.sh "$$SNAPSHOT_BIN"; exit "$$RESULT"
