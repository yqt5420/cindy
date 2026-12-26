import { build } from 'esbuild';
import { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { createHash } from 'node:crypto';
import { gunzipSync, gzipSync } from 'node:zlib';
import { legalFiles } from './distribution-files.mjs';
import { fileURLToPath } from 'node:url';

export function matchesImporter(importer, suffix) {
  return importer.replaceAll('\\', '/').endsWith(suffix);
}

const root = fileURLToPath(new URL('../../../', import.meta.url));
const managementMessages = {};
for (const locale of ['en','zh-CN','zh-TW','zh-Hans-x-lzh','de','es','fr','ja','ko','pt-BR','pt-PT']) {
  const directory = resolve(root, 'apps/mobile/src/i18n/locales', locale);
  const devices = JSON.parse(readFileSync(resolve(directory, 'devices.json'), 'utf8'));
  const { status, detail, lastSeen, emptyTitle, emptyCopy } = devices.presentation.deviceList;
  const { details, fields, currentlyOnline, availableSection, offlineSection, showAllOffline, showFewerOffline, unknown } = devices.management;
  const shared = JSON.parse(readFileSync(resolve(directory, 'sharedTask.json'), 'utf8'));
  const plugins = JSON.parse(readFileSync(resolve(directory, 'plugins.json'), 'utf8'));
  const deviceLink = JSON.parse(readFileSync(resolve(directory, 'deviceLink.json'), 'utf8'));
  const connection = deviceLink.avatarConnection;
  const connectionNotice = {
    cachedHistoryTitle: deviceLink.cachedHistory.title,
    cachedHistoryHint: deviceLink.cachedHistory.hint,
    syncing: deviceLink.recovery.syncing,
    syncingHint: deviceLink.recovery.syncingHint,
    syncFailed: devices.list.syncFailed,
    authFailedTitle: deviceLink.authFailedTitle,
    authFailedHint: deviceLink.authFailedHint,
    deviceRemovedTitle: deviceLink.deviceRemovedTitle,
    deviceRemovedHint: deviceLink.deviceRemovedHint,
    tooManyConnectionsTitle: deviceLink.tooManyConnectionsTitle,
    tooManyConnectionsHint: deviceLink.tooManyConnectionsHint,
    versionMismatchTitle: deviceLink.versionMismatchTitle,
    versionMismatchHint: deviceLink.versionMismatchHint,
  };
  const session = JSON.parse(readFileSync(resolve(directory, 'session.json'), 'utf8'));
  const message = JSON.parse(readFileSync(resolve(directory, 'message.json'), 'utf8'));
  const group = JSON.parse(readFileSync(resolve(directory, 'groupChat.json'), 'utf8'));
  const automations = JSON.parse(readFileSync(resolve(directory, 'automations.json'), 'utf8'));
  const models = JSON.parse(readFileSync(resolve(directory, 'models.json'), 'utf8'));
  const giftCard = JSON.parse(readFileSync(resolve(directory, 'giftCard.json'), 'utf8'));
  managementMessages[locale] = { status, detail, lastSeen, emptyTitle, emptyCopy, details, fields, currentlyOnline,
    availableSection, offlineSection, showAllOffline, showFewerOffline, unknown, other: devices.usageOther,
    unnamed: devices.cloudCompanion.unknownDevice, tasks: devices.list.menu.showDeviceTasks, current: devices.glance.current,
    installed: plugins.installed, joinedEmpty: shared.joinedEmptyTitle, filters: automations.filters,
    searchSchedules: automations.searchPlaceholder, searchPlugins: plugins.search, plans: devices.usagePlans, connection, connectionNotice,
    models: {
      picker: models.picker,
      options: models.options,
      unified: models.unified,
      modelGroups: models.modelGroups,
      contextWindowSwitch: models.contextWindowSwitch,
      switchOutcome: models.switchOutcome,
      modelHiddenReselect: session.common.modelHiddenReselect,
    },
    mentions: { ambiguous: group.errors.mentionAmbiguous, all: group.mention.all, allBots: group.mention.allBots, allHint: group.mention.allHint,
      allBotsHint: group.mention.allBotsHint, assistant: group.mention.groupBuddyTag, buddy: group.groupSettings.teammateTag,
      owner: group.settings.roles.owner, admin: group.settings.roles.admin, member: group.settings.roles.member, guest: group.settings.roles.guest,
      companionOf: group.groupSettings.companionOf, paused: group.memberStatus.paused, unavailable: group.memberStatus.unavailable,
      external: group.externalBadge },
    unread: plugins.unread, usageWaiting: devices.usageWaiting, usageUpdateDesktop: devices.usageUpdateDesktop,
    localScope: devices.usageOnlyDevice, allScope: devices.presentation.home.allComputers,
    preview: devices.list.preview, viewAllRuns: devices.list.viewAllRuns,
    taskDetail: {
      replyFailed: session.tail.replyFailed,
      showErrorDetails: session.tail.showErrorDetails,
      hideErrorDetails: session.tail.hideErrorDetails,
      continueTask: session.tail.continueTask,
      dismissNotice: session.tail.dismissNotice,
      retrySend: message.queue.retrySend,
      automationOriginNamed: message.renderer.automationOriginNamed,
      automationOrigin: message.renderer.automationOrigin,
      expand: message.renderer.expand,
      collapse: message.renderer.collapse,
      expandMessage: message.renderer.expandMessage,
      collapseMessage: message.renderer.collapseMessage,
    },
    giftCard: {
      title: giftCard.title,
      from: giftCard.from,
      doneTitle: giftCard.doneTitle,
      doneDescriptionNoDate: giftCard.doneDescriptionNoDate,
      doneDescriptionPurchased: giftCard.doneDescriptionPurchased,
      pendingTitle: giftCard.pendingTitle,
      pendingDescription: giftCard.pendingDescription,
      pendingDescriptionPurchased: giftCard.pendingDescriptionPurchased,
    },
    companionImport: devices.companionImport,
    today: session.menu.usage.today, tokenUnit: session.menu.usage.tokenUnit, lastUpdated: session.menu.usage.lastUpdated };
}
const bundle = await build({
  absWorkingDir: root,
  stdin: {
    resolveDir: root,
    contents: `
      export { resolveWorktreeEligibility, buildWorktreeCreateRequest, parseWorktreeCreateResult } from './apps/mobile/src/session/newSessionWorktree.ts';
      export { planUploadImageResize, UPLOAD_IMAGE_MAX_LONG_EDGE, UPLOAD_IMAGE_MIN_SHORT_EDGE, UPLOAD_IMAGE_MAX_PIXELS, UPLOAD_IMAGE_HARD_MAX_LONG_EDGE } from './packages/maker-shared/src/uploadImageResize.ts';
      export { normalizeRemoteOpDirEntries, buildFileBrowserGridItems, filterFileNameMatches } from './packages/maker-shared/src/fileBrowserGrid.ts';
      export { formatGhostCommandInsertion, expandGhostCommand, parseGhostCommandWord, splitGhostDirective } from './packages/maker-shared/src/ghostCommand.ts';
      export { readSessionMenuAccountUsage } from './apps/mobile/src/session/readSessionMenuAccountUsage.ts';
      export { NATIVE_SUBSCRIPTION_DEFAULT_PROVIDER_IDS } from './packages/model-providers/src/types.ts';
      export { summarizeContextUsage, summarizeAccountRateLimits } from './packages/maker-shared/src/sessionControls.ts';
      export { patchSessionWithDeleteTarget, isTransientRemoteError } from './packages/maker-shared/src/deviceLinkContract.ts';
      export { SHARED_TASK_HOST_CHANNEL } from './packages/device-link/src/sharedTaskApi.ts';
      export { sharedTaskErrorKey } from './apps/mobile/src/device-link/sharedTaskCompatibility.ts';
      export { CINDY_MAKE_ENABLED, filterCindyMakeSharedTasks, isCindyMakeSource } from './packages/maker-shared/src/cindyMakeFeature.ts';
      export { createPluginManagementClient } from './apps/mobile/src/plugins/pluginManagementClient.ts';
      export { marketItemMatchesPlugin } from './apps/mobile/src/plugins/pluginManagementTypes.ts';
      export { DEVICE_LINK_USAGE_WIDGET_SNAPSHOT_CHANNEL } from './packages/maker-shared/src/deviceLinkContract.ts';
      export { MobileVoiceCallController } from './apps/mobile/src/voice-call/MobileVoiceCallController.ts';
      export { DL_VOICE_CALL_EVENT_CHANNEL } from './packages/device-link/src/voiceCall.ts';
      export { SHARED_TASK_CAPABILITY } from './packages/device-link/src/sharedTask.ts';
      export { createSharedTaskApi } from './packages/device-link/src/sharedTaskApi.ts';
      export { startSharedTaskAccessWatch } from './packages/device-link/src/sharedTaskAccessWatch.ts';
      export { sharedTaskHostPeer } from './packages/device-link/src/sharedTaskPeer.ts';
      export { parseAgentNetSharingInvitation } from './packages/agent-net/src/sharingInvitation.ts';
      export { parseSharedTaskInvitationIntent, parseSharedTaskInvitation, sharedTaskInvitationServer, sharedTaskAccountName, buildSharedTaskInvitationLink } from './packages/device-link/src/sharedTaskInvitation.ts';
      export { readOrcaCollabPolicy } from './packages/maker-shared/src/orcaTeam.ts';
      export { isTeammateProjectPath } from './packages/maker-shared/src/teammateProject.ts';
      export { textComposerDocument, composerDocumentFromSerializedMessage, composerDocumentProjectedText, reconcileComposerProjectedText, serializeComposerDocument } from './apps/mobile/src/session/composerDocument.ts';
      export { filterMobileDesktopCommands, parseMobileDesktopCommand, buildLearnStartRequest } from './apps/mobile/src/session/desktopSlashCommands.ts';
      export { buildQueueRowPresentation, queueItemVisibleText, isHiddenPendingQueueClientId, mapVisibleQueueTargetIndex, isExecutionPausedLocks, isQueueEffectivelyPaused, hasBlockingQueueInteractionLock } from './packages/maker-shared/src/queue.ts';
      export { prepareMobileQueuedSessionReferences, prepareMobileQueuedSessionReferencesForSteer } from './apps/mobile/src/session/sessionReferences.ts';
      export { parseGoalCommand } from './packages/maker-shared/src/goalCommand.ts';
      export { detectComposerPluginTrigger, appendComposerPluginTrigger, filterComposerPlugins, placeComposerPlugin } from './apps/mobile/src/session/composerPlugins.ts';
      export { composerSlashInvocationName, detectComposerTrigger, mergeSlashCommands, filterSlashCommands, filterAtResources, insertSlashCommand, insertAtResource, serializeAtResource } from './packages/maker-shared/src/composerPalette.ts';
      export { canUseLocalCodexRateLimitControl } from './apps/mobile/src/session/sessionControls.ts';
      export { summarizeCodexRateLimitReset } from './packages/maker-shared/src/sessionControls.ts';
      export { parseOrcaTeamWorkers, indexActiveOrcaWorkersByLead, getActiveOrcaWorkersForLead } from './packages/maker-shared/src/orcaTeam.ts';
      export { ORCA_EXECUTION_DEVICES_CHANNEL } from './packages/device-link/src/orcaRemoteWorker.ts';
      export { TASK_TAG_COLORS, taskTagNameKey } from './packages/maker-shared/src/taskTags.ts';
      export { default as zhTagNames } from './apps/mobile/src/i18n/locales/zh-CN/taskTags.json';
      export { default as enTagNames } from './apps/mobile/src/i18n/locales/en/taskTags.json';
      export { PROJECT_EMOJIS, validProjectIcon } from './packages/maker-shared/src/projectIcons.ts';
      export { parseProjectDirectories } from './packages/maker-shared/src/projectDirectories.ts';
      export { SIDEBAR_GET_PROJECT_ORDER_CHANNEL, SIDEBAR_APPLY_PROJECT_ORDER_CHANNEL, SIDEBAR_PROJECT_ORDER_CHANGED_CHANNEL, parseSyncedProjectOrderSnapshot, normalizeProjectOrderPath, isHostLocalProjectKey } from './packages/maker-shared/src/projectOrderSync.ts';
      export { parseHostProjectAliasesSnapshot, resolveProjectDirectories, projectAliasComparisonKey, PROJECT_SETTINGS_SET_CHANNEL, resolveProjectIcon, resolveProjectNotificationsMuted, PROJECT_ALIASES_GET_CHANNEL } from './packages/maker-shared/src/projectAliasSync.ts';
      export { PROJECT_AUTO_ICON_CHANNEL, PROJECT_ICON_IMAGE_CHANNEL, isProjectImage, isProjectImageDraft, parseAutomaticProjectIcon, parseProjectLetters, defaultProjectLetters, defaultProjectColor, projectDirectoryName } from './packages/maker-shared/src/projectIcons.ts';
      export { redactSensitiveText, requiresAgentErrorConfigurationChange } from './packages/maker-shared/src/errorRedaction.ts';
      export { isHookSchedulerOrigin } from './packages/maker-shared/src/messageSource.ts';
      export { AUTOMATION_USER_MESSAGE_VISUAL_LINE_THRESHOLD, AUTOMATION_USER_MESSAGE_COLLAPSED_LINES, LONG_USER_MESSAGE_VISUAL_LINE_THRESHOLD, LONG_USER_MESSAGE_COLLAPSED_LINES, shouldAutoCollapseUserMessageContent, truncateTextToVisualLines } from './apps/mobile/src/session/userMessageCollapse.ts';
      export { projectHistoryWorkLines } from './packages/maker-shared/src/historyWorkLines.ts';
      export { projectWorkActivities } from './packages/maker-shared/src/workActivityProjection.ts';
      export { buildMessageToolResultPairing, isAgentTaskToolCall, parseMessageToolUse } from './packages/maker-shared/src/messageNormalize.ts';
      export { formatPayloadToolUseSummary } from './packages/maker-shared/src/payloadSummary.ts';
      export { describeToolUse } from './packages/maker-shared/src/toolUseDescriptor.ts';
      export { isToolResultFailureLike } from './packages/maker-shared/src/messagePresentation.ts';
      export { tokenizeThinkingText } from './packages/maker-shared/src/thinkingText.ts';
      export { formatToolRowText, summarizeTodoCardPresentation } from './packages/maker-shared/src/messagePresentation.ts';
      export { formatToolResultCompactionBytes, parseToolResultCompactionMarker } from './packages/maker-shared/src/toolResultCompaction.ts';
      export { TOOL_ROW_VERB_I18N_KEY, INTENT_ROW_VERB_KEY } from './apps/mobile/src/i18n/agentActionVerbKeys.ts';
      export { agentActionRow as englishTool } from './apps/mobile/src/i18n/locales/en/chat.json';
      export { normalizeAnnotationPoint, shouldAppendAnnotationPoint, drawAnnotationStrokes, summarizeAnnotationRegions, ANNOTATION_STROKE_COLOR } from './packages/maker-shared/src/imageAnnotation.ts';
      export { splitRichAnswer, RichAnswerStream, RichInteractionMemory, RichSubmissionController, richResolvedValues, richLabel, richAction, richSendText, richOptions, richRange, richChart, richLinePlot, richVector, richMediaSource, richTableColumns, richTableRows, richDisplay, richSafeUrl, richOpenTarget, richRepeat, richRepeatScope, richCallPreview, richCallOptions, RichCallController, RICH_ANSWER_CALL_CHANNEL, richMarkTools, richMarks, richMarksValue, richNextMarkId } from './packages/maker-shared/src/richAnswer.ts';
      export { groupWorkRuns, isDeliveryProseText, isSteerUserRow, formatDuration } from './packages/maker-shared/src/messageRender.ts';
      export { findMessageTodoInsertions, isAgentPlanToolName, isPlanUserBoundary, applyCodexPlanSnapshotOnDone } from './packages/maker-shared/src/messageRender.ts';
      export { isContinuationMessage } from './packages/maker-shared/src/syntheticTrigger.ts';
      export { FILE_INLINE_MAX_BYTES } from './packages/device-link/src/fileAccess.ts';
      export { RemoteDesktopViewerSession } from './packages/device-link/src/remoteDesktopViewerSession.ts';
      export { resolveDesktopIceServers, REMOTE_DESKTOP_ICE_CONFIG_PATH } from './packages/device-link/src/remoteDesktopIceConfig.ts';
      export { REMOTE_DESKTOP_CHANNEL, REMOTE_DESKTOP_MAX_CLIPBOARD_CHARS, REMOTE_DESKTOP_MAX_FRAME_BYTES } from './packages/device-link/src/remoteDesktop.ts';
      export { USER_BUBBLE_PRESETS, bubbleHueColor, parseUserBubblePreference, resolveUserBubbleColors } from './packages/maker-shared/src/userBubbleAppearance.ts';
      export { isOwnUserBubble } from './apps/mobile/src/session/userBubbleOwnership.ts';
      export { sharedTaskAuthorName, sharedTaskAuthorAccountId } from './packages/maker-shared/src/sharedTask.ts';
      export { resolveRemoteInvokeTimeoutMs } from './packages/device-link/src/invokePolicy.ts';
      export { messageCostParts } from './packages/maker-shared/src/usageCostDetails.ts';
      export { formatCompactTokens } from './packages/maker-shared/src/usageFormat.ts';
      export { normalizeUsageCostRows, groupUsageCostRows } from './packages/maker-shared/src/usageCostDetails.ts';
      export { parseOrcaWorkerRoles } from './packages/device-link/src/orcaWorkerRoles.ts';
      export { isLocalOnlyProviderForAgent } from './packages/model-providers/src/provider-identity.ts';
      export { isSubscriptionDirectRoute } from './packages/model-providers/src/classification.ts';
      export { isSubagentResultError, normalizeAgentTaskTerminalStatus } from './packages/maker-shared/src/agentTask.ts';
      export { remotePrStatuses, prStatusQuery, sessionPrUrl, parseSessionPrUrl, prNumberLabel } from './packages/maker-shared/src/sessionPrRefs.ts';
      export { createWorkerLabel, ORCA_PREDEFINED_WORKER_ROLES, ORCA_WORKER_ROLE_MAX_LENGTH } from './packages/maker-shared/src/orcaTeam.ts';
      export { formatRemoteMoney, resolveSessionTotalMoney, normalizeRemoteMoney } from './apps/mobile/src/session/remoteMoney.ts';
      export { readSentPastedTextRanges, readSentSlashCommandRanges } from './apps/mobile/src/session/sentMessageAtoms.ts';
      export { boundAgentReferenceText, readAgentInputReferences } from './packages/maker-shared/src/agentInputProjection.ts';
      export { collectBotMessageTimeGroups, formatBotMessageGroupTime } from './packages/maker-shared/src/botTimeline.ts';
      export { ambiguousBotGroupMentionLabels, botGroupMentionTone, findBotGroupMentionQuery, insertBotGroupMention, resolveBotGroupMentions, retainBotGroupTrackedMentions } from './packages/maker-shared/src/botGroupMentions.ts';
      export { botGroupQuoteFromMessage, buildBotGroupQuoteCard, readBotGroupQuoteCard } from './packages/maker-shared/src/botGroupQuote.ts';
      export { resolveHomeAvatarConnection, resolveHomeAvatarNoticeState } from './apps/mobile/src/session/homeAvatarConnection.ts';
      export { isBlockingConnectionIssue, isOptimisticConnectionError, resolveConnectionBannerVisibility, resolveConnectionBannerSyncActionVisibility, resolveHomeDeviceDisconnected } from './apps/mobile/src/components/connectionBannerVisibility.ts';
      export { CONNECTION_NOTICE_DELAY_MS } from './apps/mobile/src/components/connectionNoticeDelay.ts';
      export const managementMessages = ${JSON.stringify(managementMessages)};
      export { isMobilePlatform, deviceDisplayName, compareDevicesByName, toDeviceListItems, toDeviceListItem, platformLabel } from './packages/maker-shared/src/deviceList.ts';
      export { buildDeviceManagementSections, DEVICE_MANAGEMENT_OFFLINE_PREVIEW_COUNT, deviceManagementStatusText } from './apps/mobile/src/session/deviceManagementSections.ts';
      export { readChatReplyQuote } from './packages/maker-shared/src/chatReplyQuote.ts';
      export { isSyntheticTriggerText } from './packages/maker-shared/src/syntheticTrigger.ts';
      export { buildTaskDeepLink } from './packages/maker-shared/src/brandIdentity.ts';
      export { isSharedTaskPeer } from './packages/device-link/src/sharedTaskPeer.ts';
      export { hasBotGroupCollection, botGroupMemberLinks, botGroupResourceRef, botGroupChatDataFromResource, BOT_GROUP_CLIENT_PRIMITIVES } from './apps/mobile/src/session/botGroupRemote.ts';
      export { createConversationListState } from './packages/maker-shared/src/chatConversationList.ts';
      export function createRoomMemberSearch(members) {
        return require('./packages/maker-shared/src/botGroupMemberSearch.ts').createBotGroupMemberSearch(members);
      }
      export { chatGroupMentionRoster, chatGroupOwnerName, sortBotGroupMentionCandidates, botGroupMentionOptions, isActiveBotGroupMember } from './packages/maker-shared/src/botGroupPresentation.ts';
      export { botGroupMemberMentionLabels, botGroupMentionDisplayName, botGroupMentionMember, chatMessageMentions,
        LEGACY_BOT_GROUP_ALL_BOTS_LABELS, splitMobileBotGroupMentionSegments } from './apps/mobile/src/session/botGroupMentions.ts';
      export { BOT_GROUP_ASSISTANT_AVATAR } from './packages/maker-shared/src/botGroupChat.ts';
      export { botGroupListMessage, botGroupListTaskTitle, botGroupActivityAt, chatGroupMemberName } from './packages/maker-shared/src/botGroupPresentation.ts';
      export { botGroupMessageSummaryText, readBotGroupTaskCard, readBotGroupThreadShareCard, computeBotGroupSlowmodeCooldownMs, normalizeBotGroupSlowmodeSeconds, canLockBotGroupTopic } from './packages/maker-shared/src/botGroupChat.ts';
      export { HomeDeviceSyncLimiter, readHomeSessionList } from './apps/mobile/src/session/homeDeviceSync.ts';
      export { HOME_LIST_FOCUS_REUSE_MAX_MS } from './apps/mobile/src/session/homeListFreshness.ts';
      export { PeerRecoveryScheduler } from './packages/device-link/src/peerRecoveryScheduler.ts';
      export { INDEFINITE_SNOOZE_UNTIL } from './packages/maker-shared/src/liveTaskPriority.ts';
      export { taskSnoozeOptions, formatTaskSnoozeTime } from './packages/maker-shared/src/taskSnoozeOptions.ts';
      export { parseMobilePiSessionTree } from './apps/mobile/src/session/piSessionTreeModel.ts';
      export { resolveMobileSessionRightStatus } from './apps/mobile/src/session/sessionRightStatus.ts';
      export { mobileSessionBulkPatch } from './packages/maker-shared/src/sessionSelection.ts';
      export { resolveTeammateStatus } from './packages/maker-shared/src/teammateStatus.ts';
      export { isTeammateTask } from './apps/mobile/src/session/teammateTaskSource.ts';
      export { readBotCollaborationMeta, readBotTaskResults, botTaskResultKey, placeBotTaskCardsAfterIntroduction } from './packages/maker-shared/src/botCollaboration.ts';
      export { parseSessionDeepLinkUrl, isCindyDeepLinkUrl, parseProjectDeepLinkUrl, projectDisplayName, extractSessionLinkIds } from './apps/mobile/src/session/sessionLinks.ts';
      export { taskInboxSection, taskSnoozeUntil, isTeammateOwnInboxTask, liveTaskPriorityRank, parseAutoRunStartedAt } from './packages/maker-shared/src/liveTaskPriority.ts';
      export { remoteSessionDisplayTitle, formatRemoteSessionSidebarTime, buildSessionScheduleIndex, automationGroupKey, inboxAutoRunStartedAt } from './packages/maker-shared/src/sessionList.ts';
      export { normalizeScheduleList, normalizeScheduleRuns } from './packages/maker-shared/src/scheduleModel.ts';
      export { historyAfter } from './packages/maker-shared/src/historyAfter.ts';
      export { HistoryViewController } from './packages/maker-shared/src/historyViewController.ts';
      export { historyDetailRevision, historyViewLeaves, isHistoryViewUnavailable } from './packages/maker-shared/src/historyView.ts';
      export { DEVICE_LINK_CAPABILITY_HISTORY_VIEW_V1 } from './packages/device-link/src/transport.ts';
      export { exportDeviceFile } from './packages/device-link/src/fileAccess.ts';
      export { readTokenSpeedSnapshot, receiveTokenSpeedSnapshot, emptyRateHistory, recordTokenSpeed, recordRunningTokenRate, RATE_SAMPLE_FRESH_MS } from './packages/maker-shared/src/runningTokenRateHistory.ts';
      export { getSessionListCollapseView } from './packages/maker-shared/src/sessionListCollapse.ts';
      export { sessionTaskProjectIconDirectory, onDemandWorktreeRequest } from './packages/maker-shared/src/worktreePaths.ts';
      export { getSessionArchivedActivityAt, getSessionInboxActivityAt, hasPendingSessionInterruption } from './packages/maker-shared/src/sessionActivity.ts';
      export { resolveLoginStage } from './apps/mobile/src/auth/loginSkinLayout.ts';
      export { buildLegacyAttachmentOssRef, parseAttachmentOssRef, isSharedTaskMediaKey } from './packages/device-link/src/attachmentOssRef.ts';
      export { DeviceLinkClient } from './packages/device-link/src/client.ts';
      export { permissionModeOrAsk } from './packages/maker-shared/src/permissionMode.ts';
      export { questionToolImageRefs } from './packages/maker-shared/src/payloadSummary.ts';
      export { findAskQuestionContextTarget, buildAskUserFollowUpIndex, formatAsyncQuestionReplyDisplay, formatAsyncQuestionSupplement, isAnsweredAsyncQuestionClientId, isAsyncQuestionReplyClientId, asyncQuestionReplyDisplayText, normalizeAskQuestions, normalizeAskSkippedKeys, classifyAskUserCard, answerKey, askQuestionOptions, askAnswerError, encodeSingleSelectAnswer, encodeMultiSelectAnswer, selectionFromAnswer, buildPermissionReviewPresentation } from './packages/maker-shared/src/interaction.ts';
      export { readRemoteTextSnapshot, reconcileRemoteText, consumeRemoteSessionSync } from './packages/maker-shared/src/remoteTextStream.ts';
      export { isTurnContinuationBoundaryEvent } from './packages/maker-shared/src/turnContinuation.ts';
      export { providerMonogram, buildMobileModelSections, flattenProviderSections, isSelectedSourceDisconnected } from './apps/mobile/src/session/providerModelSections.ts';
      export { actualSourceIdForModel, nativeDefaultSourceId, getModel, chatEligibleSourcesForModel, modelSupportsFastMode } from './packages/model-providers/src/registry.ts';
      export { orderEffortsForDisplay } from '@cindy/model-providers/effort-resolution';
      export { unifiedModelEntries, resolveStoredModelEntry } from '@cindy/model-providers/unified-selection';
      export { withEffectiveModelContextWindows, remoteInvocationModels } from '@cindy/model-providers/remote-models';
      export { modelBrand as resolveModelBrand } from '@cindy/model-providers/model-brand';
      export { isCustomRoutedProvider } from './packages/model-providers/src/provider-identity.ts';
      export { isModelVisible, resolveModelIconKind } from './packages/model-providers/src/sections.ts';
      export { mobileUnifiedEntries, listedMobileEntries, resolveMobileModelConfig, sameConfiguration, addModelFavorite, matchesEntry, modelKey } from './apps/mobile/src/session/unifiedMobileModels.ts';
      export { modelNeedsReselection } from './apps/mobile/src/session/modelReselection.ts';
      export { quickSpeedOf, quickSpeedFast, subtitleWithoutEffort } from './apps/mobile/src/session/modelQuickConfig.ts';
      export { mobileCostMarks, mobileQuotaSource, mobileCycleQuota, mobileWeeklyQuota, quotaCountdown, mobileProviderAccountTitle } from './apps/mobile/src/session/mobileModelRowPresentation.ts';
      export { PLUGIN_ENGINE_AGENT_KIND, PLUGIN_ENGINE_PROVIDER_PREFIX, isPluginEngineProviderId, isPluginEngineSessionKind, pluginEngineKeyFromProviderId, pluginEngineHostRoutedProviderId, MOBILE_SOURCE_ROUTE_PROVIDER_PREFIX, isMobileSourceRouteProviderId } from './apps/mobile/src/session/pluginEngineIdentity.ts';
      export { parseCompanionModelGroups, MODEL_GROUP_EFFORTS } from './apps/mobile/src/session/companionProfileData.ts';
      export { MODEL_FAVORITES_GET, MODEL_FAVORITES_APPLY, MODEL_FAVORITES_CHANGED, parseModelFavorites, MODEL_GROUP_FAVORITE_PROVIDER_ID, MODEL_GROUP_FAVORITE_WIRE_AGENT, PLUGIN_ENGINE_FAVORITE_WIRE_AGENT, agentDeviceFavoriteSource, parseAgentDeviceFavoriteSource, parseProviderShareFavoriteSource } from './packages/device-link/src/modelFavorites.ts';
      export { pickPluginEngineWeeklyQuota, effectivePluginWindowMinutes } from './packages/maker-shared/src/pluginEngineQuota.ts';
      export { quotaLevelFromRemaining } from './packages/maker-shared/src/quotaLevel.ts';
      export { resolveProviderLogoKind, isProviderLogoKind, PROVIDER_LOGO_PATHS, MODEL_SPECTRUM_COLORS,
        CINDY_MARK_TRANSFORM, CINDY_MARK_PATH, CINDY_MARK_EARRING_PATH, CINDY_MARK_EARRING_COLOR } from './packages/model-providers/src/providerBranding.ts';
      export { OPENAI_PROVIDER_PATH, ANTHROPIC_PROVIDER_PATH, XD_SYMBOL_PATHS, XD_VIEW_BOX } from './apps/mobile/src/components/vendorIconPaths.ts';
      export { resolveProviderSvgColorScheme } from './apps/mobile/src/session/resolveProviderSvgColorScheme.ts';
      export { PROTOCOL_VERSION, providerPickerListArgs, isScopedPeer,
        CONTROLLER_CAPABILITY_MAKER_EVENT_BATCH_V1,
        CONTROLLER_CAPABILITY_SESSION_TEXT_SNAPSHOT_V1,
        CONTROLLER_CAPABILITY_EXACT_MESSAGE_NOT_FOUND_V1,
        CONTROLLER_CAPABILITY_PLUGIN_ENGINE_SWITCH_INTENT_V1,
        CONTROLLER_CAPABILITY_SET_MODEL_EXPLICIT_PROVIDER_NULL_V1,
        CONTROLLER_CAPABILITY_PROVIDER_LOGO_KINDS_V2,
        DEVICE_LINK_CAPABILITY_BACKGROUND_LINK_V1 } from './packages/device-link/src/protocol.ts';
      export { CONTROLLER_CAPABILITY_SESSION_LIST_MESSAGES_V1 } from './packages/device-link/src/sessionMessageReuse.ts';
      export { CONTROLLER_CAPABILITY_UNSENT_INPUTS_V1, projectionContainsInput, remoteInputRefusal } from './packages/device-link/src/inputDelivery.ts';
      export { MAKER_EVENT_BATCH_CHANNEL } from './packages/device-link/src/topics.ts';
      export { readVoiceCallRecord } from './apps/desktop/src/shared/voiceConversation.ts';
      export { dbToMakerAgentKind, dbToMakerEngineKind } from './apps/desktop/src/shared/agentKindConversion.ts';
      export { BOT_AVATAR_MAX_BYTES, isManagedBotAvatarUrl } from './apps/desktop/src/shared/botAvatarValue.ts';
      export { sniffMediaMime } from './apps/desktop/src/main/cindy-media/sniffMediaMime.ts';
      export { classifyChatPathLinkTarget, classifyInlineCodePathCandidate, findBareFilePathMatch, isAbsolutePathShape, isUncPathOutsideWorkdir, pathDisplayName, resolveChatAbsPath, toWorkdirRel } from './apps/mobile/src/session/chatPathCandidate.ts';
      export { parseMobileMarkdown, parseMobileMarkdownIncremental, parseMobileMarkdownInlines, mobileMarkdownListMarkerText, mobileMarkdownTableToTsv, collectMobileMarkdownImages, mobileMarkdownImageTitle, mobileMarkdownInlineImageSize } from './apps/mobile/src/session/messageMarkdown.ts';
      export { tokenizeCode } from './apps/mobile/src/session/codeHighlight.ts';
      export { isMobileMarkdownImageDirectUrl, normalizeImageUrlScheme, mobileMarkdownImageUrlForWorkdir, mobileMarkdownManagedImagePreviewUrl } from './apps/mobile/src/session/markdownImageSource.ts';
      export { buildMessageContentLayout } from './apps/mobile/src/session/messageContentLayout.ts';
      export { richVisualStyle } from './packages/maker-shared/src/richAnswer.ts';
      export { getFileVisualKind } from './packages/maker-shared/src/filePresentation.ts';
      export { isPayloadDesktopLocalMediaUrl, extractPayloadToolResultMedia, extractPayloadToolResultFiles, managedToolMediaKind } from './packages/maker-shared/src/payloadSummary.ts';
      export { buildMobileVoiceDictionaryEntryViews, isFresherSameHostMobileVoiceDictionarySnapshot } from './apps/mobile/src/session/mobileVoiceDictionarySnapshot.ts';
      export { DEVICE_LINK_VOICE_DICTIONARY_GET_CHANNEL, DEVICE_LINK_MEDIA_FETCH_CHANNEL } from './packages/maker-shared/src/deviceLinkContract.ts';
      export { REMOTE_RESOURCE_PROTOCOL_VERSION, REMOTE_RESOURCE_INVOKE_CHANNEL, resolveRemoteText } from './packages/device-link/src/remoteResources.ts';
      export { COMPANION_IMPORT_BOTS_PRIMITIVE, COMPANION_IMPORT_CHUNK_PRIMITIVE, COMPANION_IMPORT_GROK_BOT_PRIMITIVE, compactCompanionImportSelection, companionImportIssueKey, companionImportReasonKey, remoteCompanionImportApi, toggleCompanionImportEntries } from './packages/maker-shared/src/companionImport.ts';
      export { projectGiftCardPreview, projectGiftCardRedemption, giftCardCodeFromInput, giftCardCodeRegion, giftCardFaceName } from './packages/maker-shared/src/giftCard.ts';
      export { giftCardAmountLabel } from './packages/maker-shared/src/giftCardAmount.ts';
      export { HTML_SNAPSHOT_CSP, withSnapshotHtmlCsp } from './packages/maker-shared/src/htmlPreviewCsp.ts';
      export { HTML_SNAPSHOT_MAX_ENTRIES, HTML_SNAPSHOT_MAX_BYTES } from './apps/mobile/src/session/htmlDirectorySnapshot.ts';
      export { publishGroupInvite } from './apps/mobile/src/chat/publishGroupInvite.ts';
      export { uploadPublicAvatar, GROUP_AVATAR_MAX_BYTES } from './apps/mobile/src/chat/publicAvatarUpload.ts';
      export { shareableProviders } from './apps/mobile/src/provider-share/providerShareManagementPresentation.ts';
      export { authApiBaseUrl, deviceLinkApiBaseUrl, chatApiBaseUrl, shareBaseUrl, ossApiBaseUrl } from './config/endpoint.json';
    `,
  },
  banner: { js: "import systemDateTime from '@ohos.systemDateTime'; import harmonyUrl from '@ohos.url'; " +
    "const harmonyNow = () => systemDateTime.getUptime(systemDateTime.TimeType.ACTIVE); " +
    "const harmonyURL = harmonyUrl.URL; const harmonySearchParams = harmonyUrl.URLParams;" },
  define: { 'performance.now': 'harmonyNow', URL: 'harmonyURL', URLSearchParams: 'harmonySearchParams', '__DEV__': 'false' },
  metafile: true, bundle: true, minify: true, legalComments: 'none', format: 'esm', target: 'es2021',
  nodePaths: [fileURLToPath(new URL('node_modules', import.meta.url))],
  outfile: 'apps/harmony/entry/src/main/ets/services/protocol.generated.js',
  plugins: [{
    name: 'cindy-workspace',
    setup(b) {
      b.onResolve({filter:/^@cindy\/device-link$/}, ({importer}) =>
        matchesImporter(importer, '/agent-net/src/portableBytes.ts') ? {path:resolve(root,'packages/device-link/src/selfHostedRelayAuth.ts')} : undefined);
      b.onResolve({filter:/^@cindy\/plugin-protocol$/}, ({importer})=>
        matchesImporter(importer, '/pluginManagementTypes.ts') ? {path:resolve(root,'packages/plugin-protocol/src/toolUi.ts')}:undefined);
      b.onResolve({filter:/^@cindy\/auth-client$/}, ({importer})=>
        matchesImporter(importer, '/authOwnerGeneration.ts') ? {path:resolve(root,'packages/auth-client/src/accountMetadata.ts')}:undefined);
      b.onResolve({filter:/^@cindy\/device-link$/}, ({importer})=>matchesImporter(importer, '/pluginManagementClient.ts') ?
        {path:'plugin-channels',namespace:'harmony'}:undefined);
      b.onLoad({filter:/^plugin-channels$/,namespace:'harmony'},()=>({resolveDir:root,contents:
        "export {isSharedTaskPeer} from './packages/device-link/src/sharedTaskPeer'; export {isProviderSharePeer} from './packages/device-link/src/providerSharePeer'; export {REMOTE_RESOURCE_INVOKE_CHANNEL,REMOTE_RESOURCE_MANIFEST_CHANNEL} from './packages/device-link/src/remoteResources';"}));
      b.onResolve({filter:/^@cindy\/device-link$/}, ({importer})=>matchesImporter(importer, '/MobileVoiceCallController.ts') ?
        {path:'voice-call-link',namespace:'harmony'}:undefined);
      b.onLoad({filter:/^voice-call-link$/,namespace:'harmony'},()=>({resolveDir:root,contents:
        "export * from './packages/device-link/src/voiceCall'; export { remoteVoiceExitIntent } from './packages/device-link/src/voiceExitIntent';"}));
      b.onResolve({filter:/^@cindy\/voice-input-core$/}, ({importer}) =>
        matchesImporter(importer, '/MobileVoiceCallController.ts') ? {path:resolve(root,'packages/voice-input-core/src/SpeakerGate.ts')} : undefined);
      b.onResolve({filter:/^\.\/pluginEngines$/}, ({importer}) =>
        matchesImporter(importer, '/providerModelSections.ts') ? {path:resolve(root,'apps/mobile/src/session/pluginEngineIdentity.ts')} : undefined);
      b.onResolve({filter:/^@\/session\/pluginEngines$/}, ({importer}) =>
        matchesImporter(importer, '/providerShareManagementPresentation.ts') ? {path:resolve(root,'apps/mobile/src/session/pluginEngineIdentity.ts')} : undefined);
      b.onResolve({filter:/^\.\/sourceRouteProviders$/}, ({importer}) =>
        matchesImporter(importer, '/mobileModelRowPresentation.ts') ? {path:resolve(root,'apps/mobile/src/session/pluginEngineIdentity.ts')} : undefined);
      b.onResolve({filter:/^@\/device-link\/remoteResources$/}, ({importer}) =>
        matchesImporter(importer, '/companionProfileData.ts') ? {path:'companion-remote-resources',namespace:'harmony'} : undefined);
      b.onLoad({filter:/^companion-remote-resources$/,namespace:'harmony'}, () => ({contents:'export function normalizeRemoteCollectionItems() { return []; }'}));
      b.onResolve({filter:/^@\/api\/expoAndroidDnsFailure$/}, () => ({path:resolve(root,'apps/mobile/src/api/expoAndroidDnsFailure.ts')}));
      b.onResolve({filter:/^@\/debug\/mobileDebugLog$/}, ({importer})=>
        matchesImporter(importer, '/mobileVoiceDiagnostics.ts') ? {path:'voice-diagnostic',namespace:'harmony'}:undefined);
      b.onLoad({filter:/^voice-diagnostic$/,namespace:'harmony'},()=>({contents:'export function mobileDebugLog() {}'}));
      b.onResolve({filter:/^i18next$/}, ({importer})=>
        matchesImporter(importer, '/messageMarkdown.ts') ? {path:'markdown-i18n',namespace:'harmony'}:undefined);
      b.onLoad({filter:/^markdown-i18n$/,namespace:'harmony'},()=>({contents:"export default { t: () => '图片' };"}));
      b.onResolve({filter:/^@cindy\/maker-shared\/svg-to-rich-vector$/}, ({importer})=>
        matchesImporter(importer, '/messageMarkdown.ts') ? {path:'svg-fence-lang',namespace:'harmony'}:undefined);
      b.onLoad({filter:/^svg-fence-lang$/,namespace:'harmony'},()=>({contents:"export function isSvgFenceLanguage(language) { return language?.trim().toLowerCase() === 'svg'; }"}));
      b.onResolve({filter:/^@cindy\/device-link$/}, ({importer})=>
        matchesImporter(importer, '/sessionLinks.ts') ? {path:resolve(root,'packages/device-link/src/sharedTaskPeer.ts')}:undefined);
      b.onResolve({filter: /^@cindy\//}, ({path}) => {
        const [, name, ...subpath] = path.split('/');
        const dir = resolve(root, 'packages', name);
        const pkg = JSON.parse(readFileSync(resolve(dir, 'package.json'), 'utf8'));
        const target = pkg.exports?.[subpath.length ? './' + subpath.join('/') : '.'] ?? pkg.main;
        return { path: resolve(dir, typeof target === 'string' ? target : target.import ?? target.default) };
      });
    }
  }]
});

const rawDir = resolve(root, 'apps/harmony/entry/src/main/resources/rawfile');
mkdirSync(rawDir, { recursive: true });
const source = readFileSync(resolve(root, 'apps/mobile/src/session/richContentAssets.generated.ts'), 'utf8').replace(/\r\n/g, '\n');
const inventory = JSON.parse(readFileSync(resolve(root, 'docs/legal/vendor/harmony-asset-licenses.json'), 'utf8'));
if (createHash('sha256').update(source).digest('hex') !== inventory.assetSha256) {
  throw new Error('Update the Harmony asset license inventory for the changed mobile rich-content bundle');
}
const sbom = JSON.parse(readFileSync(resolve(root, legalFiles['mobile-harmony.spdx.json']), 'utf8'));
const packages = new Set(sbom.packages.map(pkg => pkg.name + '@' + pkg.versionInfo));
for (const pkg of inventory.packages) {
  if (!packages.has(pkg.name + '@' + pkg.version)) throw new Error('Regenerate Harmony SBOM for ' + pkg.name);
}
for (const [input, usage] of Object.entries(Object.values(bundle.metafile.outputs)[0].inputs)) {
  const normalizedInput = input.replace(/\\/g, '/');
  if (!usage.bytesInOutput || !normalizedInput.includes('node_modules/')) continue;
  let dir = dirname(resolve(root, input));
  while (!existsSync(resolve(dir, 'package.json')) && dirname(dir) !== dir) dir = dirname(dir);
  const pkg = JSON.parse(readFileSync(resolve(dir, 'package.json'), 'utf8'));
  if (!packages.has(pkg.name + '@' + pkg.version)) throw new Error('Missing Harmony HAP notice for ' + input);
}
const legalDir = resolve(rawDir, 'legal');
mkdirSync(legalDir, { recursive: true });
for (const [name, relative] of Object.entries(legalFiles)) copyFileSync(resolve(root, relative), resolve(legalDir, name));
const visualAssets = Object.fromEntries(source
  .split('\n').flatMap(line => {
    const m = /^export const (MOBILE_\w+) = (".*");$/.exec(line);
    return m ? [[m[1], JSON.parse(m[2])]] : [];
  }));
const drawio = readFileSync(resolve(root,'apps/desktop/src/renderer/vendor/drawio/viewer-static.min.js'),'utf8');
const mermaid = visualAssets.MOBILE_MERMAID_JS || gunzipSync(readFileSync(resolve(root,'apps/mobile/assets/webview-runtimes/mermaid.cgz'))).toString('utf8');
const mermaidStyleRuntime = `(function(){
  var DB_CLASS='cindyDatabaseCard',DB_ICON_W=15,DB_ICON_RES=24,FC_PAD=10,RANK_SP=52;
  function parseHex(c){var h=String(c||'').trim().replace(/^#/,'');if(h.length===3&&/^[0-9a-fA-F]{3}$/.test(h))return[parseInt(h[0]+h[0],16),parseInt(h[1]+h[1],16),parseInt(h[2]+h[2],16)];if(h.length===6&&/^[0-9a-fA-F]{6}$/.test(h))return[parseInt(h.slice(0,2),16),parseInt(h.slice(2,4),16),parseInt(h.slice(4,6),16)];return null;}
  function mixHex(fg,bg,w){var a=parseHex(fg),b=parseHex(bg);if(!a||!b)return bg;w=Math.max(0,Math.min(1,w));var h=function(n){return Math.round(n).toString(16).padStart(2,'0');};return '#'+h(a[0]*w+b[0]*(1-w))+h(a[1]*w+b[1]*(1-w))+h(a[2]*w+b[2]*(1-w));}
  function buildCss(dark){
    var p=dark?{se:'#1E1E1E',bd:'#2E2E2E',tp:'#F3F2EE',ts:'#A8A59E',ac:'#60A5FA'}:{se:'#FFFFFC',bd:'#E7E5E0',tp:'#1A1918',ts:'#6F6D68',ac:'#2563EB'};
    var nf=mixHex(p.tp,p.se,.04),ns=mixHex(p.tp,p.se,.24),df=mixHex(p.ac,p.se,.08),ds=mixHex(p.ac,p.se,.5),lc=mixHex(p.tp,p.se,.52),dbf=mixHex(p.ac,p.se,.04),dbs=mixHex(p.ac,p.se,.3),dbi=mixHex(p.ac,p.tp,.8);
    var fc='.node .label-container{fill:'+nf+';stroke:'+ns+';}.node rect.basic.label-container:not([rx]),.cluster rect{rx:14px;ry:14px;}.node .nodeLabel p{text-align:center;}.node .label>:has(>div){overflow:visible;}.node .label-container.decision{fill:'+df+';stroke:'+ds+';stroke-linejoin:round;}.cluster rect{fill:'+p.se+';stroke:'+p.bd+';}.node .label,.cluster-label,.flowchartTitleText{font-weight:500;}.label text,.label span,.cluster-label span,.cluster-label text,.flowchartTitleText{color:'+p.tp+';fill:'+p.tp+';}.flowchart-link,.marker{stroke:'+lc+';}.flowchart-link{stroke-linejoin:round;stroke-linecap:round;}.flowchart-link.edge-thickness-normal{stroke-width:1.5px;}.marker{fill:'+lc+';}.marker[id$="-pointEnd"] .arrowMarkerPath,.marker[id$="-pointStart"] .arrowMarkerPath{stroke:none;}.edgeLabel,.edgeLabel p,.labelBkg{background-color:transparent;}.edgeLabel .labelBkg:has(.edgeLabel:not(:empty)){padding:3px 8px;border-radius:12px;background-color:'+p.se+';font-size:13px;font-weight:500;}.edgeLabel rect{opacity:1;fill:'+p.se+';}.edgeLabel span,.edgeLabel text{fill:'+p.ts+';color:'+p.ts+';}';
    var db='.node.'+DB_CLASS+' .label>*>div{box-sizing:border-box;padding-left:24px;}.node rect.label-container.database{fill:'+dbf+';stroke:'+dbs+';}.node .database-icon path{fill:none;stroke:'+dbi+';stroke-width:1.6px;stroke-linejoin:round;}';
    return {fc:fc,db:db};
  }
  function shouldStyle(parsed){
    if(!parsed||!parsed.diagramType)return false;
    var c=parsed.config||{};
    return (parsed.diagramType==='flowchart-v2'||parsed.diagramType==='flowchart'||parsed.diagramType==='flowchart-elk')&&!c.theme&&!c.themeVariables&&!c.themeCSS&&!c.look;
  }
  async function dbLayout(src){
    if((!src.includes('[(')&&!src.includes('@{'))||src.includes(DB_CLASS))return src;
    var d=await mermaid.mermaidAPI.getDiagramFromText(src);
    var vs=d&&d.db&&d.db.getVertices?d.db.getVertices():null;
    if(!vs)return src;
    var types={cylinder:1,cyl:1,db:1,database:1},re=/^[\\p{L}\\p{N}\\p{M}_.-]+$/u,ids=[];
    vs.forEach(function(v){if(v&&v.type&&types[v.type]&&!v.icon&&!v.img&&typeof v.id==='string'&&re.test(v.id))ids.push(v.id);});
    if(!ids.length)return src;
    var lines=[src];for(var i=0;i<ids.length;i++)lines.push(ids[i]+'@{ shape: rect }');
    lines.push('class '+ids.join(',')+' '+DB_CLASS);
    var out=lines.join('\\n');
    return out.length<=50000?out:src;
  }
  function roundRects(f){var rs=f.querySelectorAll('.node rect.basic.label-container:not([rx]),.cluster rect:not([rx])');for(var i=0;i<rs.length;i++){rs[i].setAttribute('rx','14');rs[i].setAttribute('ry','14');}}
  function bboxHost(){
    if(document&&document.createElementNS){var t=document.createElementNS('http://www.w3.org/2000/svg','text');var p=t?Object.getPrototypeOf(t):null;if(p&&typeof p.getBBox==='function')return p;}
    if(typeof SVGElement!=='undefined'&&SVGElement.prototype&&typeof SVGElement.prototype.getBBox==='function')return SVGElement.prototype;
    return null;
  }
  async function renderDb(id,layout,reserve){
    if(!reserve)return{rendered:await mermaid.render(id,layout),dbMetrics:null};
    var metrics={},host=bboxHost(),orig=host?host.getBBox:null,had=host?Object.prototype.hasOwnProperty.call(host,'getBBox'):false,desc=had?Object.getOwnPropertyDescriptor(host,'getBBox'):null;
    if(host&&orig){
      host.getBBox=function(){
        var box=orig.call(this);
        var tag=this&&this.tagName?String(this.tagName).toLowerCase():'';
        if(tag==='text'&&this.closest){
          var dn=this.closest('.node.'+DB_CLASS);
          if(dn&&this.closest('.label')){
            if(dn.id&&box&&Number.isFinite(box.x)&&Number.isFinite(box.width))metrics[dn.id]={x:box.x,width:box.width};
            if(box&&Number.isFinite(box.width)){var rw=box.width+DB_ICON_RES;return typeof DOMRect==='function'?new DOMRect(box.x,box.y,rw,box.height):{x:box.x,y:box.y,width:rw,height:box.height};}
          }
        }
        return box;
      };
    }
    try{return{rendered:await mermaid.render(id,layout),dbMetrics:metrics};}
    finally{if(host&&orig){if(had&&desc)Object.defineProperty(host,'getBBox',desc);else delete host.getBBox;}}
  }
  function addDbIcons(f,metrics,padX){
    var rs=f.querySelectorAll('.node.'+DB_CLASS+' rect.label-container'),fp=Number.isFinite(padX)&&padX>0?padX:FC_PAD*2;
    for(var i=0;i<rs.length;i++){
      var r=rs[i];r.classList.add('database');
      var node=r.closest?r.closest('.node'):null,ic=document.createElementNS('http://www.w3.org/2000/svg','g');
      ic.setAttribute('class','database-icon');ic.setAttribute('aria-hidden','true');
      var fo=node?node.querySelector('.label foreignObject'):null;
      if(fo){ic.setAttribute('transform','translate('+(-(Number(fo.getAttribute('width'))||0)/2)+', -10)');}
      else{
        var rx=Number(r.getAttribute('x'))||0,lg=node?node.querySelector('.label'):null,et=lg?(lg.getAttribute('transform')||''):'';
        var m=et.match(/translate\\(\\s*([+-]?[\\d.]+)(?:[\\s,]+([+-]?[\\d.]+))?\\s*\\)/),tx=m?(Number(m[1])||0):0,ty=m&&m[2]!==undefined?Number(m[2]):0;
        var mt=metrics&&node&&node.id?metrics[node.id]:null,ix,sx;
        if(mt&&Number.isFinite(mt.width)&&Number.isFinite(mt.x)){if(mt.width>0){ix=-(mt.width+DB_ICON_RES)/2;sx=(ix+DB_ICON_RES)-(tx+mt.x);}else{ix=-DB_ICON_W/2;sx=0;}}
        else{ix=rx+fp;sx=DB_ICON_RES/2;}
        if(lg&&sx!==0){if(m)lg.setAttribute('transform',et.replace(m[0],'translate('+(tx+sx)+', '+ty+')'));else lg.setAttribute('transform',('translate('+sx+', 0) '+et).trim());}
        ic.setAttribute('transform','translate('+ix+', -10)');
      }
      var pt=document.createElementNS('http://www.w3.org/2000/svg','path');
      pt.setAttribute('d','M0 4.25a7.5 2.5 0 1 0 15 0a7.5 2.5 0 1 0 -15 0v11.5a7.5 2.5 0 0 0 15 0V4.25M0 10a7.5 2.5 0 0 0 15 0');
      ic.appendChild(pt);if(r.parentNode)r.parentNode.insertBefore(ic,r.nextSibling);
    }
  }
  function styleDecisions(f){
    var ps=f.querySelectorAll('.node polygon.label-container');
    for(var i=0;i<ps.length;i++){
      var pg=ps[i],raw=pg.getAttribute('points'),pts=[];
      if(pg.points&&pg.points.length===4){for(var j=0;j<4;j++)pts.push({x:pg.points[j].x,y:pg.points[j].y});}
      else if(raw){var tk=raw.trim().split(/\\s+/);for(var k=0;k<tk.length;k++){var pr=tk[k].split(',');if(pr.length===2)pts.push({x:Number(pr[0]),y:Number(pr[1])});}}
      if(pts.length!==4)continue;
      var bt=pts[0],rg=pts[1],tp=pts[2],lf=pts[3],rad=bt.x;
      if(!(rad>0)||bt.y!==0||rg.x!==2*rad||rg.y!==-rad||tp.x!==rad||tp.y!==-2*rad||lf.x!==0||lf.y!==-rad)continue;
      pg.classList.add('decision');
      if(!pg.matches||!pg.matches('.node.default > polygon:not([style])'))continue;
      var rr=Math.min(14,rad*0.32),side=(rad-rr)*Math.SQRT2+2*rr,rect=document.createElementNS('http://www.w3.org/2000/svg','rect');
      rect.setAttribute('class',pg.getAttribute('class')||'');rect.setAttribute('rx',String(rr));rect.setAttribute('ry',String(rr));
      rect.setAttribute('x',String(-side/2));rect.setAttribute('y',String(-side/2));rect.setAttribute('width',String(side));rect.setAttribute('height',String(side));
      rect.setAttribute('transform',((pg.getAttribute('transform')||'')+' translate('+rad+' '+(-rad)+') rotate(45)').trim());
      if(pg.parentNode)pg.parentNode.replaceChild(rect,pg);
    }
  }
  function smoothLinks(f){
    if(f.querySelector('.cluster,.node .label-container:not(rect.basic)'))return;
    var ls=f.querySelectorAll('.edgeLabels .label[data-id]'),lm={};
    for(var i=0;i<ls.length;i++){if(ls[i].textContent&&ls[i].textContent.trim())lm[ls[i].getAttribute('data-id')]=1;}
    var es=f.querySelectorAll('.edgePaths > path.flowchart-link[data-points][marker-end]:not([marker-start])');
    for(var j=0;j<es.length;j++){
      var e=es[j],eid=e.getAttribute('data-id'),me=e.getAttribute('marker-end')||'';
      if((eid&&lm[eid])||!me.endsWith('pointEnd)'))continue;
      var pts=null;try{var p=JSON.parse(atob(e.getAttribute('data-points')||''));if(Array.isArray(p)&&p.length===3&&p.every(function(q){return q&&Number.isFinite(q.x)&&Number.isFinite(q.y);}))pts=p;}catch(_){}
      if(!pts)continue;
      var s=pts[0],m=pts[1],en=pts[2];
      if(en.y-s.y!==RANK_SP||s.x===en.x||(m.x-s.x)*(en.x-m.x)<0)continue;
      var y=en.y-5;
      if(Math.abs(en.x-s.x)<=6){e.setAttribute('d','M'+m.x+','+s.y+'V'+y);continue;}
      var b=(y-s.y)*0.57;
      e.setAttribute('d','M'+s.x+','+s.y+'C'+s.x+','+(s.y+b)+' '+en.x+','+(y-b)+' '+en.x+','+y);
    }
  }
  window.__renderStyledMermaid=async function(id,src,dark){
    var css=buildCss(dark),base={startOnLoad:false,suppressErrorRendering:true,securityLevel:'strict',theme:dark?'dark':'default',fontFamily:'inherit',htmlLabels:false,maxTextSize:50000,flowchart:{useMaxWidth:false,htmlLabels:false},sequence:{useMaxWidth:false},class:{useMaxWidth:false},state:{useMaxWidth:false},er:{useMaxWidth:false},gantt:{useMaxWidth:false,useWidth:760},journey:{useMaxWidth:false},pie:{useMaxWidth:false}};
    mermaid.initialize(base);
    var parsed=await mermaid.parse(src),styled=shouldStyle(parsed),layout=src;
    if(styled){
      try{layout=await dbLayout(src);}catch(_){layout=src;}
      var horiz=/^\\s*(?:graph|flowchart(?:-elk)?)\\s+(?:LR|RL)\\b/im.test(src);
      mermaid.initialize(Object.assign({},base,{themeCSS:layout===src?css.fc:css.fc+css.db,themeVariables:{fontSize:'15px'},flowchart:{useMaxWidth:false,htmlLabels:false,curve:horiz?'monotoneX':'monotoneY',wrappingWidth:240,padding:FC_PAD,nodeSpacing:40,rankSpacing:RANK_SP}}));
    }
    var hasDb=layout!==src,res;
    try{res=await renderDb(id,layout,hasDb);}catch(err){if(!hasDb)throw err;layout=src;hasDb=false;res=await renderDb(id,src,false);}
    if(!styled)return res.rendered.svg;
    var cfg=(parsed&&parsed.config)||{},fc=cfg.flowchart||{},isH=/^\\s*(?:graph|flowchart(?:-elk)?)\\s+(?:LR|RL)\\b/im.test(src);
    var sm=!isH&&!fc.curve&&fc.padding==null&&!/\\blinkStyle\\b|\\bcurve\\s*:/i.test(src);
    var pad=Number.isFinite(Number(fc.padding))&&Number(fc.padding)>0?Number(fc.padding):FC_PAD;
    var tpl=document.createElement('template');tpl.innerHTML=res.rendered.svg;
    roundRects(tpl.content);if(hasDb)addDbIcons(tpl.content,res.dbMetrics,pad*2);if(sm)smoothLinks(tpl.content);styleDecisions(tpl.content);
    return tpl.innerHTML;
  };
})();`;
for (const kind of ['math','diagram','drawio']) {
  const math = kind === 'math';
  const library = kind==='drawio' ? drawio : math ? visualAssets.MOBILE_KATEX_JS : mermaid;
  if (!library) throw new Error('Missing mobile visual assets');
  const render = kind==='drawio'
    ? "root.textContent='';const el=document.createElement('div');root.appendChild(el);el.setAttribute('data-mxgraph',JSON.stringify({xml:text,nav:true,resize:true,toolbar:'zoom layers pages','dark-mode':dark?'1':'0','check-visible-state':false}));GraphViewer.createViewerForElement(el);"
    : math
    ? "window.katex.render(text,root,{displayMode:true,throwOnError:false,trust:false,strict:'warn'});"
    : "const svg=await window.__renderStyledMermaid('diagram'+revision,text,!!dark); if(seq===revision) root.innerHTML=svg;";
  const html = '<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">' +
    '<meta http-equiv="Content-Security-Policy" content="default-src \'none\'; script-src \'unsafe-inline\'; style-src \'unsafe-inline\'; img-src data:; font-src data:">' +
    '<style>html,body{margin:0;background:transparent;font:15px sans-serif}#root{overflow:auto;overflow-wrap:anywhere}svg{max-width:100%;height:auto}pre{white-space:pre-wrap}' +
    (math ? visualAssets.MOBILE_KATEX_CSS : '') + '</style><div id="root"></div><script>' + (kind==='drawio'?'var mxLoadResources=false;var mxLoadStylesheets=false;':'') + library.replace(/<\/script/gi,'<\\/script') +
    '</script>' + (kind==='diagram' ? '<script>' + mermaidStyleRuntime + '</script>' : '') +
    '<script>let seq=0;window.paint=async function(text,ink,dark){const revision=++seq;const root=document.getElementById("root");root.textContent=text;root.style.color=ink;try{' +
    render + '}catch{if(seq===revision)root.textContent=text;}};</script>';
  const legacyPath = resolve(rawDir, 'answer-' + kind + '.generated.html');
  rmSync(legacyPath, { force: true });
  writeFileSync(resolve(rawDir, 'answer-' + kind + '.generated.html.gz'), gzipSync(Buffer.from(html, 'utf8'), { level: 9 }));
}
