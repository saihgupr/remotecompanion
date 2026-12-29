#import <Foundation/Foundation.h>

FOUNDATION_EXPORT NSString *const RCDocumentsDir;
FOUNDATION_EXPORT NSString *const RCDocumentsBackupsDir;
FOUNDATION_EXPORT NSString *const RCDocumentsLegacyDir;
FOUNDATION_EXPORT NSString *const RCDocumentsMigrationMarkerName;

FOUNDATION_EXPORT NSString *RCDocsPath(NSString *name);
FOUNDATION_EXPORT NSString *RCDocsLegacyPath(NSString *name);
FOUNDATION_EXPORT NSString *RCDocsWritePath(NSString *name);
FOUNDATION_EXPORT NSString *RCDocsReadPath(NSString *name);
FOUNDATION_EXPORT NSArray<NSString *> *RCDocsPathCandidates(NSString *name);
FOUNDATION_EXPORT BOOL RCDocumentsMigrationComplete(void);
FOUNDATION_EXPORT BOOL RCDocumentsMigrateLegacy(void);

#if defined(RC_DOCUMENTS_PATHS_TESTING)
FOUNDATION_EXPORT BOOL RCDocumentsMigrationCompleteAtDocumentsRoot(NSString *documentsRoot);
FOUNDATION_EXPORT BOOL RCDocumentsMigrateAtDocumentsRoot(NSString *documentsRoot);
#endif
