import "./activitypub-core.js";

const detector = globalThis.__hackersPubDetector;

export const {
    ACTIVITYPUB_ACCEPT_HEADER,
    DEFAULT_SETTINGS,
    SUPPORTED_ACTOR_TYPES,
    SUPPORTED_POST_TYPES,
    parseMediaType,
    isActivityPubMediaType,
    normalizeHttpUrl,
    normalizePageKey,
    normalizeHostname,
    isHackersPubHost,
    extractActivityPubLinkFromLinks,
    extractFediverseCreator,
    normalizeFediverseHandle,
    findActivityPubAlternateInLinkHeader,
    classifyActivityPubDocument,
    isStaleSpaLink,
    buildHackersPubActivityPubURL,
    buildHackersPubProfileURL,
    normalizeSettings,
    isHostDisabled,
    shouldShowBanner,
    shouldAutoOpen,
    shouldAutoProbeInPopup,
    isRelevantHeadMutation,
} = detector;

export default detector;
