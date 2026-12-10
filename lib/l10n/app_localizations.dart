import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
      : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// Application title (task switcher / window title)
  ///
  /// In en, this message translates to:
  /// **'File Browser'**
  String get appTitle;

  /// Generic dialog dismiss / abort button
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get actionCancel;

  /// Generic delete action (buttons, menus, tooltips)
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get actionDelete;

  /// Generic copy-to-clipboard action
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get actionCopy;

  /// Generic retry action after a failure
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get actionRetry;

  /// Generic rename action (sheet item, dialog title, confirm button)
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get actionRename;

  /// Generic download action
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get actionDownload;

  /// Generic create action (FAB tooltip, new-folder confirm)
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get actionCreate;

  /// Generic share action (system share-sheet)
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get actionShare;

  /// Move action in the selection bar
  ///
  /// In en, this message translates to:
  /// **'Move'**
  String get actionMove;

  /// Generic dialog close button
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get actionDone;

  /// Opens the file details sheet
  ///
  /// In en, this message translates to:
  /// **'Details'**
  String get actionDetails;

  /// Hand a file off to a native app
  ///
  /// In en, this message translates to:
  /// **'Open with…'**
  String get actionOpenWith;

  /// Pause a transfer
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get actionPause;

  /// Resume a paused transfer
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get actionResume;

  /// Lock the app (sign out, keep credentials)
  ///
  /// In en, this message translates to:
  /// **'Lock'**
  String get actionLock;

  /// Sign out and erase stored credentials
  ///
  /// In en, this message translates to:
  /// **'Sign out & forget'**
  String get actionSignOutForget;

  /// Skip this item in a conflict prompt
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get actionSkip;

  /// Keep both files in a conflict prompt (auto-renames)
  ///
  /// In en, this message translates to:
  /// **'Keep both'**
  String get actionKeepBoth;

  /// Overwrite the existing item in a conflict prompt
  ///
  /// In en, this message translates to:
  /// **'Overwrite'**
  String get actionOverwrite;

  /// Generic confirm button to proceed after a warning
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get actionContinue;

  /// Login screen app bar title
  ///
  /// In en, this message translates to:
  /// **'Connect to File Browser'**
  String get loginTitle;

  /// Label of the server URL field
  ///
  /// In en, this message translates to:
  /// **'Server URL'**
  String get loginServerUrlLabel;

  /// Hint (example value) for the server URL field
  ///
  /// In en, this message translates to:
  /// **'http://192.168.1.1:8080'**
  String get loginServerUrlHint;

  /// Label of the username field
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get loginUsernameLabel;

  /// Label of the password field
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get loginPasswordLabel;

  /// Validator message for an empty required field
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get loginValidationRequired;

  /// Validator message when the server URL scheme is not http or https
  ///
  /// In en, this message translates to:
  /// **'Use an http:// or https:// server URL'**
  String get loginValidationHttpsOnly;

  /// Login submit button
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get loginContinue;

  /// Tooltip to reveal the password
  ///
  /// In en, this message translates to:
  /// **'Show password'**
  String get loginShowPassword;

  /// Tooltip to obscure the password
  ///
  /// In en, this message translates to:
  /// **'Hide password'**
  String get loginHidePassword;

  /// Lock screen headline
  ///
  /// In en, this message translates to:
  /// **'File Browser is locked'**
  String get lockTitle;

  /// Biometric unlock button
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get lockUnlock;

  /// Lock screen action to forget and set up another server
  ///
  /// In en, this message translates to:
  /// **'Use a different server'**
  String get lockUseDifferentServer;

  /// Source selection screen app bar title
  ///
  /// In en, this message translates to:
  /// **'Choose a source'**
  String get sourceSelectTitle;

  /// Lock action labelled with the signed-in username
  ///
  /// In en, this message translates to:
  /// **'Lock ({username})'**
  String lockWithUser(String username);

  /// Label of the root breadcrumb (the source root)
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get breadcrumbsRoot;

  /// Bottom navigation label: file manager
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get navFiles;

  /// Bottom navigation label: photo and video gallery
  ///
  /// In en, this message translates to:
  /// **'Gallery'**
  String get navGallery;

  /// Bottom navigation label: music library
  ///
  /// In en, this message translates to:
  /// **'Music'**
  String get navMusic;

  /// Tooltip: navigate to the parent directory
  ///
  /// In en, this message translates to:
  /// **'Up'**
  String get browserUpTooltip;

  /// Tooltip: open search
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get browserSearchTooltip;

  /// Tooltip: open the sort menu
  ///
  /// In en, this message translates to:
  /// **'Sort'**
  String get browserSortTooltip;

  /// Tooltip: switch the file listing from the grid to a list
  ///
  /// In en, this message translates to:
  /// **'List view'**
  String get browserViewAsList;

  /// Tooltip: switch the file listing from the list to the grid
  ///
  /// In en, this message translates to:
  /// **'Grid view'**
  String get browserViewAsGrid;

  /// Tooltip: reload the directory listing
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get browserRefreshTooltip;

  /// Tooltip: overflow menu
  ///
  /// In en, this message translates to:
  /// **'More options'**
  String get browserMoreOptionsTooltip;

  /// Sort menu: by name
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get sortName;

  /// Sort menu: by size
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get sortSize;

  /// Sort menu: by modification date
  ///
  /// In en, this message translates to:
  /// **'Date modified'**
  String get sortDateModified;

  /// Gallery order: most recently modified first
  ///
  /// In en, this message translates to:
  /// **'Newest first'**
  String get gallerySortNewest;

  /// Gallery order: least recently modified first
  ///
  /// In en, this message translates to:
  /// **'Oldest first'**
  String get gallerySortOldest;

  /// Overflow menu: choose the default download folder
  ///
  /// In en, this message translates to:
  /// **'Download folder'**
  String get browserMenuDownloadFolder;

  /// Empty state of the directory grid
  ///
  /// In en, this message translates to:
  /// **'This folder is empty'**
  String get browserEmptyFolder;

  /// Selection app bar title: number of selected items
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String browserSelectedCount(int count);

  /// Tooltip: leave multiselect mode
  ///
  /// In en, this message translates to:
  /// **'Exit selection'**
  String get browserExitSelectionTooltip;

  /// Tooltip: select every visible item
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get browserSelectAll;

  /// Tooltip: clear the selection
  ///
  /// In en, this message translates to:
  /// **'Deselect all'**
  String get browserDeselectAll;

  /// Action sheet: download a folder as a zip archive
  ///
  /// In en, this message translates to:
  /// **'Download as zip'**
  String get browserDownloadAsZip;

  /// Create/show a public share link (sheet item and dialog title)
  ///
  /// In en, this message translates to:
  /// **'Share link'**
  String get browserShareLink;

  /// Title of the save-location dialog
  ///
  /// In en, this message translates to:
  /// **'Save download to'**
  String get browserSaveDownloadTo;

  /// Shown when no custom download folder is set
  ///
  /// In en, this message translates to:
  /// **'App storage (default)'**
  String get browserAppStorageDefault;

  /// Button that opens the directory picker
  ///
  /// In en, this message translates to:
  /// **'Change folder…'**
  String get browserChangeFolder;

  /// Snackbar after picking a default download folder
  ///
  /// In en, this message translates to:
  /// **'Downloads will save to {path}'**
  String browserDownloadsSaveTo(String path);

  /// Snackbar when a download is enqueued
  ///
  /// In en, this message translates to:
  /// **'Downloading {name}…'**
  String browserDownloadingItem(String name);

  /// Snackbar while fetching a file for open-with
  ///
  /// In en, this message translates to:
  /// **'Opening {name}…'**
  String browserOpeningItem(String name);

  /// Error: no native app handles the file type
  ///
  /// In en, this message translates to:
  /// **'No app installed can open {name}.'**
  String browserNoAppToOpen(String name);

  /// Error opening a file
  ///
  /// In en, this message translates to:
  /// **'Could not open {name}: {error}'**
  String browserCouldNotOpen(String name, String error);

  /// Label of the rename text field
  ///
  /// In en, this message translates to:
  /// **'New name'**
  String get browserNewNameLabel;

  /// Error snackbar when a rename fails
  ///
  /// In en, this message translates to:
  /// **'Rename failed: {error}'**
  String browserRenameFailed(String error);

  /// Delete confirmation dialog title for one item
  ///
  /// In en, this message translates to:
  /// **'Delete {name}?'**
  String browserDeleteItemTitle(String name);

  /// Delete confirmation body for a folder
  ///
  /// In en, this message translates to:
  /// **'This deletes the folder and everything in it.'**
  String get browserDeleteFolderWarning;

  /// Delete confirmation body for a file
  ///
  /// In en, this message translates to:
  /// **'This cannot be undone.'**
  String get browserDeleteFileWarning;

  /// Error snackbar when a delete fails
  ///
  /// In en, this message translates to:
  /// **'Delete failed: {error}'**
  String browserDeleteFailed(String error);

  /// Delete confirmation dialog title for a selection
  ///
  /// In en, this message translates to:
  /// **'Delete {count} item(s)?'**
  String browserDeleteCountTitle(int count);

  /// Delete confirmation body for a selection
  ///
  /// In en, this message translates to:
  /// **'Selected files and folders (with their contents) will be permanently deleted. This cannot be undone.'**
  String get browserDeleteSelectedWarning;

  /// Error snackbar listing per-item delete failures
  ///
  /// In en, this message translates to:
  /// **'Delete failed for {count} item(s):\n{failures}'**
  String browserDeleteFailedFor(int count, String failures);

  /// Snackbar when a multi-item zip download is enqueued
  ///
  /// In en, this message translates to:
  /// **'Downloading {count} item(s) as zip…'**
  String browserDownloadingCountZip(int count);

  /// Destination picker title for a move
  ///
  /// In en, this message translates to:
  /// **'Move to'**
  String get browserMoveTo;

  /// Destination picker title for a copy
  ///
  /// In en, this message translates to:
  /// **'Copy to'**
  String get browserCopyTo;

  /// Destination picker confirm for a move
  ///
  /// In en, this message translates to:
  /// **'Move here'**
  String get browserMoveHere;

  /// Destination picker confirm for a copy
  ///
  /// In en, this message translates to:
  /// **'Copy here'**
  String get browserCopyHere;

  /// Past-tense verb used in move batch summaries
  ///
  /// In en, this message translates to:
  /// **'Moved'**
  String get browserVerbMoved;

  /// Past-tense verb used in copy batch summaries
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get browserVerbCopied;

  /// Batch move/copy summary when some items failed
  ///
  /// In en, this message translates to:
  /// **'{verb} {succeeded}, skipped {skipped}; {failedCount} failed:\n{failures}'**
  String browserBatchFailedSummary(String verb, int succeeded, int skipped,
      int failedCount, String failures);

  /// Batch move/copy summary when the user aborted mid-batch
  ///
  /// In en, this message translates to:
  /// **'Cancelled; {verb} {succeeded}, skipped {skipped}'**
  String browserBatchCancelledSummary(String verb, int succeeded, int skipped);

  /// Batch move/copy success summary; skippedSuffix is empty or browserSkippedSuffix
  ///
  /// In en, this message translates to:
  /// **'{verb} {succeeded} item(s){skippedSuffix}'**
  String browserBatchDoneSummary(
      String verb, int succeeded, String skippedSuffix);

  /// Suffix appended to the batch success summary when items were skipped
  ///
  /// In en, this message translates to:
  /// **', skipped {count}'**
  String browserSkippedSuffix(int count);

  /// Name-conflict dialog title
  ///
  /// In en, this message translates to:
  /// **'Already exists'**
  String get conflictTitle;

  /// Name-conflict dialog body
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" already exists in the destination.'**
  String conflictBody(String name);

  /// Checkbox to reuse the conflict choice for the rest of the batch
  ///
  /// In en, this message translates to:
  /// **'Apply to all remaining'**
  String get conflictApplyToAll;

  /// Error when a download cannot start because the session is gone
  ///
  /// In en, this message translates to:
  /// **'Cannot download: session expired. Sign in again.'**
  String get errorSessionExpiredDownload;

  /// Error when open-with cannot start because the session is gone
  ///
  /// In en, this message translates to:
  /// **'Cannot open: session expired. Sign in again.'**
  String get errorSessionExpiredOpen;

  /// Error when an upload cannot start because the session is gone
  ///
  /// In en, this message translates to:
  /// **'Cannot upload: session expired. Sign in again.'**
  String get errorSessionExpiredUpload;

  /// Error when a transfer retry cannot start because the session is gone
  ///
  /// In en, this message translates to:
  /// **'Cannot retry: session expired. Sign in again.'**
  String get errorSessionExpiredRetry;

  /// Error when sending file copies cannot start because the session is gone
  ///
  /// In en, this message translates to:
  /// **'Cannot share: session expired. Sign in again.'**
  String get errorSessionExpiredShare;

  /// Error snackbar when a folder upload fails
  ///
  /// In en, this message translates to:
  /// **'Folder upload failed: {error}'**
  String browserFolderUploadFailed(String error);

  /// Snackbar when a picked folder contains no files
  ///
  /// In en, this message translates to:
  /// **'No files found in \"{name}\"'**
  String browserNoFilesFoundIn(String name);

  /// Snackbar when a folder upload is enqueued
  ///
  /// In en, this message translates to:
  /// **'Uploading {count} file(s) from \"{name}\"…'**
  String browserUploadingCountFrom(int count, String name);

  /// Snackbar when file uploads are enqueued
  ///
  /// In en, this message translates to:
  /// **'Uploading {count} file(s)…'**
  String browserUploadingCount(int count);

  /// Snackbar fragment: number of uploads skipped due to conflicts
  ///
  /// In en, this message translates to:
  /// **'skipped {count}'**
  String browserSkippedCount(int count);

  /// Snackbar when every upload was skipped/cancelled
  ///
  /// In en, this message translates to:
  /// **'Nothing to upload'**
  String get browserNothingToUpload;

  /// Snackbar when an inbound share contains no file-backed items
  ///
  /// In en, this message translates to:
  /// **'Only files can be uploaded'**
  String get browserOnlyFilesUpload;

  /// Destination picker title for an inbound share upload
  ///
  /// In en, this message translates to:
  /// **'Upload {count} file(s) to'**
  String browserUploadCountTo(int count);

  /// Destination picker confirm for an inbound share upload
  ///
  /// In en, this message translates to:
  /// **'Upload here'**
  String get browserUploadHere;

  /// Create-folder action (menu item, dialog title, picker button)
  ///
  /// In en, this message translates to:
  /// **'New folder'**
  String get browserNewFolder;

  /// Label of the new-folder name field
  ///
  /// In en, this message translates to:
  /// **'Folder name'**
  String get browserFolderNameLabel;

  /// Error snackbar when creating a folder fails
  ///
  /// In en, this message translates to:
  /// **'Could not create folder: {error}'**
  String browserCouldNotCreateFolder(String error);

  /// Create menu: upload files
  ///
  /// In en, this message translates to:
  /// **'Upload files'**
  String get browserUploadFiles;

  /// Create menu: upload files subtitle
  ///
  /// In en, this message translates to:
  /// **'Select one or more files'**
  String get browserUploadFilesSubtitle;

  /// Create menu: upload a folder
  ///
  /// In en, this message translates to:
  /// **'Upload folder'**
  String get browserUploadFolder;

  /// Create menu: upload folder subtitle
  ///
  /// In en, this message translates to:
  /// **'Uploads the folder and its contents'**
  String get browserUploadFolderSubtitle;

  /// Per-item batch error: illegal move destination
  ///
  /// In en, this message translates to:
  /// **'Can\'t move a folder into itself or a subfolder'**
  String get batchMoveIntoSelfError;

  /// Default destination picker title
  ///
  /// In en, this message translates to:
  /// **'Choose folder'**
  String get destinationChooseFolder;

  /// Destination picker empty state (no files either)
  ///
  /// In en, this message translates to:
  /// **'No subfolders here'**
  String get destinationNoSubfolders;

  /// Destination picker empty state when only files exist
  ///
  /// In en, this message translates to:
  /// **'No subfolders ({count} file(s) hidden)'**
  String destinationNoSubfoldersHidden(int count);

  /// Confirmation snackbar after copying an error message
  ///
  /// In en, this message translates to:
  /// **'Error copied'**
  String get errorCopied;

  /// Snackbar action that copies the error text (uppercase)
  ///
  /// In en, this message translates to:
  /// **'COPY'**
  String get errorCopyAction;

  /// Shown when the modified timestamp is absent
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get fileDetailsUnknown;

  /// Confirmation snackbar after copying a detail value
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get fileDetailsCopied;

  /// Detail row label: server path
  ///
  /// In en, this message translates to:
  /// **'Path'**
  String get fileDetailsPath;

  /// Detail row label: file size
  ///
  /// In en, this message translates to:
  /// **'Size'**
  String get fileDetailsSize;

  /// Detail row label: modification time
  ///
  /// In en, this message translates to:
  /// **'Modified'**
  String get fileDetailsModified;

  /// Detail row label: file type
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get fileDetailsType;

  /// Detail row label: sha256 checksum
  ///
  /// In en, this message translates to:
  /// **'sha256'**
  String get fileDetailsSha256;

  /// Shown when the server returns an empty checksum
  ///
  /// In en, this message translates to:
  /// **'(empty)'**
  String get fileDetailsChecksumEmpty;

  /// Checksum button label while computing
  ///
  /// In en, this message translates to:
  /// **'Computing…'**
  String get fileDetailsComputing;

  /// Button that requests the sha256 checksum
  ///
  /// In en, this message translates to:
  /// **'Compute checksum (sha256)'**
  String get fileDetailsComputeChecksum;

  /// Error shown when the checksum request fails
  ///
  /// In en, this message translates to:
  /// **'Checksum failed: {error}'**
  String fileDetailsChecksumFailed(String error);

  /// Image viewer title: 1-based position, total count, file name
  ///
  /// In en, this message translates to:
  /// **'{position} / {total}  ·  {name}'**
  String galleryTitle(int position, int total, String name);

  /// Search field hint scoped to the current folder
  ///
  /// In en, this message translates to:
  /// **'Search in {name}…'**
  String searchHint(String name);

  /// Tooltip: clear the search query
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get searchClearTooltip;

  /// Search empty-query hint
  ///
  /// In en, this message translates to:
  /// **'Type to search this folder'**
  String get searchTypeToSearch;

  /// Hint when the query is below the server minimum length
  ///
  /// In en, this message translates to:
  /// **'Keep typing (at least {min} characters)'**
  String searchKeepTyping(int min);

  /// Search no-results state
  ///
  /// In en, this message translates to:
  /// **'No results for \"{query}\"'**
  String searchNoResults(String query);

  /// Error snackbar when creating a share link fails
  ///
  /// In en, this message translates to:
  /// **'Could not create share: {error}'**
  String shareCouldNotCreate(String error);

  /// Share result: link requires a password
  ///
  /// In en, this message translates to:
  /// **'Password protected'**
  String get sharePasswordProtected;

  /// Share result: link has no password
  ///
  /// In en, this message translates to:
  /// **'No password'**
  String get shareNoPassword;

  /// Confirmation snackbar after copying a share URL
  ///
  /// In en, this message translates to:
  /// **'Link copied'**
  String get shareLinkCopied;

  /// Label of the optional share password field
  ///
  /// In en, this message translates to:
  /// **'Password (optional)'**
  String get shareDialogPasswordLabel;

  /// Label of the expiry amount field
  ///
  /// In en, this message translates to:
  /// **'Expires'**
  String get shareDialogExpiresLabel;

  /// Label of the expiry unit dropdown
  ///
  /// In en, this message translates to:
  /// **'Expiry'**
  String get shareDialogExpiryLabel;

  /// Validation error for the expiry amount
  ///
  /// In en, this message translates to:
  /// **'Enter a positive number'**
  String get shareDialogPositiveNumber;

  /// Confirm button of the create-share dialog
  ///
  /// In en, this message translates to:
  /// **'Create link'**
  String get shareDialogCreateLink;

  /// Share chooser option: send local copies via the system share sheet
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Send file} other{Send {count} files}}'**
  String shareSendCopy(num count);

  /// Subtitle of the send-copy share option when available
  ///
  /// In en, this message translates to:
  /// **'Share a copy through another app'**
  String get shareSendCopySubtitle;

  /// Subtitle of the send-copy share option when the selection contains a folder
  ///
  /// In en, this message translates to:
  /// **'Folders can\'t be sent as files'**
  String get shareSendFoldersUnsupported;

  /// Subtitle of the share-link option when available
  ///
  /// In en, this message translates to:
  /// **'Create a public link on the server'**
  String get shareLinkSubtitle;

  /// Subtitle of the share-link option when more than one item is selected
  ///
  /// In en, this message translates to:
  /// **'Select a single item to share a link'**
  String get shareLinkSelectOne;

  /// Snackbar while items download to the device before the system share sheet opens
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Preparing file…} other{Preparing {count} files…}}'**
  String sharePreparingCount(num count);

  /// Error snackbar when preparing/sending file copies fails
  ///
  /// In en, this message translates to:
  /// **'Could not send: {error}'**
  String shareCouldNotSend(String error);

  /// Confirmation title before downloading a large selection for sending
  ///
  /// In en, this message translates to:
  /// **'Send large files?'**
  String get shareLargeTitle;

  /// Confirmation body before downloading a large selection for sending
  ///
  /// In en, this message translates to:
  /// **'{size} will be downloaded to your device before sharing.'**
  String shareLargeBody(String size);

  /// Shares screen title and overflow menu item
  ///
  /// In en, this message translates to:
  /// **'Shared links'**
  String get sharesTitle;

  /// Delete-share confirmation dialog title
  ///
  /// In en, this message translates to:
  /// **'Delete share link?'**
  String get sharesDeleteTitle;

  /// Delete-share confirmation dialog body
  ///
  /// In en, this message translates to:
  /// **'The public link for \"{path}\" will stop working. This cannot be undone.'**
  String sharesDeleteBody(String path);

  /// Error snackbar when deleting a share fails
  ///
  /// In en, this message translates to:
  /// **'Could not delete share: {error}'**
  String sharesCouldNotDelete(String error);

  /// Shares screen empty state
  ///
  /// In en, this message translates to:
  /// **'No shared links yet'**
  String get sharesEmpty;

  /// Shares screen empty-state hint
  ///
  /// In en, this message translates to:
  /// **'Use “Share link” on a file or folder to create one.'**
  String get sharesEmptyHint;

  /// Tooltip of the per-share actions menu
  ///
  /// In en, this message translates to:
  /// **'Share actions'**
  String get sharesActionsTooltip;

  /// Share actions menu: copy the public URL
  ///
  /// In en, this message translates to:
  /// **'Copy link'**
  String get sharesCopyLink;

  /// Status screen title and overflow menu item
  ///
  /// In en, this message translates to:
  /// **'Status'**
  String get statusTitle;

  /// Status section header: disk usage
  ///
  /// In en, this message translates to:
  /// **'Storage'**
  String get statusSectionStorage;

  /// Status section header: signed-in user
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get statusSectionAccount;

  /// Status section header: server info
  ///
  /// In en, this message translates to:
  /// **'Server'**
  String get statusSectionServer;

  /// Shown when the source reports no capacity
  ///
  /// In en, this message translates to:
  /// **'Disk usage unavailable'**
  String get statusDiskUsageUnavailable;

  /// Subtitle explaining missing disk usage
  ///
  /// In en, this message translates to:
  /// **'The server did not report capacity for this source.'**
  String get statusDiskUsageUnavailableHint;

  /// Disk usage line; used/total are humanized sizes, percent has one decimal
  ///
  /// In en, this message translates to:
  /// **'{used} of {total} used ({percent}%)'**
  String statusUsedOfTotal(String used, String total, String percent);

  /// Free space line; free is a humanized size
  ///
  /// In en, this message translates to:
  /// **'{free} free'**
  String statusFree(String free);

  /// Shown when the username is unknown
  ///
  /// In en, this message translates to:
  /// **'Unknown user'**
  String get statusUnknownUser;

  /// Shown when the user has no write permissions
  ///
  /// In en, this message translates to:
  /// **'Read-only'**
  String get statusReadOnly;

  /// Comma-joined list of granted permissions
  ///
  /// In en, this message translates to:
  /// **'Permissions: {permissions}'**
  String statusPermissions(String permissions);

  /// Permission name: create
  ///
  /// In en, this message translates to:
  /// **'create'**
  String get statusPermCreate;

  /// Permission name: modify
  ///
  /// In en, this message translates to:
  /// **'modify'**
  String get statusPermModify;

  /// Server card while settings load
  ///
  /// In en, this message translates to:
  /// **'Loading server info…'**
  String get statusLoadingServerInfo;

  /// Server card when settings are inaccessible
  ///
  /// In en, this message translates to:
  /// **'Server info unavailable'**
  String get statusServerInfoUnavailable;

  /// Subtitle explaining missing server info
  ///
  /// In en, this message translates to:
  /// **'Requires an administrator account.'**
  String get statusRequiresAdmin;

  /// Server card subtitle when signup is on
  ///
  /// In en, this message translates to:
  /// **'Signup enabled'**
  String get statusSignupEnabled;

  /// Server card subtitle when signup is off
  ///
  /// In en, this message translates to:
  /// **'Signup disabled'**
  String get statusSignupDisabled;

  /// Button that opens the shares screen
  ///
  /// In en, this message translates to:
  /// **'Manage shared links'**
  String get statusManageSharedLinks;

  /// Error when fetching a text file fails
  ///
  /// In en, this message translates to:
  /// **'Could not load {name}: {error}'**
  String textViewerCouldNotLoad(String name, String error);

  /// Shown for a zero-byte text file
  ///
  /// In en, this message translates to:
  /// **'(empty file)'**
  String get textViewerEmptyFile;

  /// Shown when a text file exceeds the preview cap; size is humanized
  ///
  /// In en, this message translates to:
  /// **'Too large to preview ({size}).'**
  String textViewerTooLarge(String size);

  /// Transfers screen title and app bar tooltip
  ///
  /// In en, this message translates to:
  /// **'Transfers'**
  String get transfersTitle;

  /// Tooltip: remove completed/failed transfers from the list
  ///
  /// In en, this message translates to:
  /// **'Clear finished'**
  String get transfersClearFinished;

  /// Transfers screen empty state
  ///
  /// In en, this message translates to:
  /// **'No transfers yet'**
  String get transfersEmpty;

  /// Semantics label of the per-transfer progress bar
  ///
  /// In en, this message translates to:
  /// **'Transfer progress'**
  String get transfersProgressSemantics;

  /// Transfer status: waiting to start
  ///
  /// In en, this message translates to:
  /// **'Queued'**
  String get transfersStatusQueued;

  /// Transfer status: running, with percent complete
  ///
  /// In en, this message translates to:
  /// **'Transferring {percent}%'**
  String transfersStatusTransferring(int percent);

  /// Transfer status: paused, with percent complete
  ///
  /// In en, this message translates to:
  /// **'Paused {percent}%'**
  String transfersStatusPaused(int percent);

  /// Transfer status: backing off before a retry
  ///
  /// In en, this message translates to:
  /// **'Waiting to retry…'**
  String get transfersStatusRetrying;

  /// Transfer status: finished successfully
  ///
  /// In en, this message translates to:
  /// **'Complete'**
  String get transfersStatusComplete;

  /// Transfer status: failed
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get transfersStatusFailed;

  /// Transfer status: canceled by the user
  ///
  /// In en, this message translates to:
  /// **'Canceled'**
  String get transfersStatusCanceled;

  /// Error shown (and copied) when video playback fails
  ///
  /// In en, this message translates to:
  /// **'Could not play video:\n{error}'**
  String videoCouldNotPlay(String error);

  /// Error shown (and copied) when audio playback fails
  ///
  /// In en, this message translates to:
  /// **'Could not play audio:\n{error}'**
  String audioCouldNotPlay(String error);

  /// Empty state title when no gallery folders are indexed
  ///
  /// In en, this message translates to:
  /// **'No albums yet'**
  String get galleryPlaceholder;

  /// Empty state title when no music folders are indexed
  ///
  /// In en, this message translates to:
  /// **'No music yet'**
  String get musicPlaceholder;

  /// Button that opens the server folder picker for a library
  ///
  /// In en, this message translates to:
  /// **'Add folders'**
  String get libraryAddFolders;

  /// Destination picker confirm when indexing a folder
  ///
  /// In en, this message translates to:
  /// **'Use this folder'**
  String get libraryUseFolder;

  /// Prompt title after a library folder is added
  ///
  /// In en, this message translates to:
  /// **'Add another folder?'**
  String get libraryAddAnotherTitle;

  /// Prompt body after a library folder is added
  ///
  /// In en, this message translates to:
  /// **'You can index more than one folder.'**
  String get libraryAddAnotherBody;

  /// Confirm button to pick another library folder
  ///
  /// In en, this message translates to:
  /// **'Add another'**
  String get libraryAddAnother;

  /// Tooltip and title for the indexed-folder list
  ///
  /// In en, this message translates to:
  /// **'Folders'**
  String get libraryManageFolders;

  /// Confirm removing a folder from the on-device index
  ///
  /// In en, this message translates to:
  /// **'Stop indexing {path}?'**
  String libraryRemoveFolderTitle(String path);

  /// Body of the remove-folder confirmation
  ///
  /// In en, this message translates to:
  /// **'This removes the folder from this device. Files stay on the server.'**
  String get libraryRemoveFolderBody;

  /// Shown while a library scan is running
  ///
  /// In en, this message translates to:
  /// **'Updating…'**
  String get libraryScanning;

  /// Shown while a chosen folder is being scanned into Gallery or Music
  ///
  /// In en, this message translates to:
  /// **'Indexing {folder}'**
  String libraryIndexingFolder(String folder);

  /// Gallery empty-state explanation
  ///
  /// In en, this message translates to:
  /// **'Choose server folders to show their photos and videos.'**
  String get galleryEmptyHint;

  /// Album tile subtitle: number of photos and videos
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 item} other{{count} items}}'**
  String galleryItemCount(num count);

  /// Move/copy destination: an indexed album
  ///
  /// In en, this message translates to:
  /// **'Another album'**
  String get galleryAnotherAlbum;

  /// Move/copy destination: open the server folder picker
  ///
  /// In en, this message translates to:
  /// **'Choose on server'**
  String get galleryChooseOnServer;

  /// Title of the album destination list
  ///
  /// In en, this message translates to:
  /// **'Choose an album'**
  String get galleryPickAlbum;

  /// Shown when move/copy has no other indexed album
  ///
  /// In en, this message translates to:
  /// **'No other albums yet'**
  String get galleryNoOtherAlbums;

  /// Music empty-state explanation
  ///
  /// In en, this message translates to:
  /// **'Choose server folders to build your music library.'**
  String get musicEmptyHint;

  /// Music home and artist row: every song
  ///
  /// In en, this message translates to:
  /// **'All songs'**
  String get musicAllSongs;

  /// Music home: browse indexed folders
  ///
  /// In en, this message translates to:
  /// **'Folder structure'**
  String get musicFolders;

  /// Music home: albums
  ///
  /// In en, this message translates to:
  /// **'Albums'**
  String get musicAlbums;

  /// Music home: artists
  ///
  /// In en, this message translates to:
  /// **'Artists'**
  String get musicArtists;

  /// Music home: on-device playlists
  ///
  /// In en, this message translates to:
  /// **'Playlists'**
  String get musicPlaylists;

  /// Music home: tracks played at least once
  ///
  /// In en, this message translates to:
  /// **'Most played'**
  String get musicMostPlayed;

  /// Music home: hearted tracks
  ///
  /// In en, this message translates to:
  /// **'Favorites'**
  String get musicFavorites;

  /// Play the visible list from the start
  ///
  /// In en, this message translates to:
  /// **'Play in order'**
  String get musicPlayInOrder;

  /// Play the visible list in random order
  ///
  /// In en, this message translates to:
  /// **'Shuffle'**
  String get musicPlayShuffled;

  /// Overflow action that starts selection
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get musicSelect;

  /// Add the selection or the current song to a playlist
  ///
  /// In en, this message translates to:
  /// **'Add to playlist'**
  String get musicAddToPlaylist;

  /// Overflow action that reorders a playlist
  ///
  /// In en, this message translates to:
  /// **'Reorder'**
  String get musicReorder;

  /// Overflow action that leaves playlist reorder mode
  ///
  /// In en, this message translates to:
  /// **'Done reordering'**
  String get musicReorderDone;

  /// Empty track list
  ///
  /// In en, this message translates to:
  /// **'No songs'**
  String get musicNoSongs;

  /// Label of the new-playlist field
  ///
  /// In en, this message translates to:
  /// **'Playlist name'**
  String get musicPlaylistName;

  /// Create a playlist
  ///
  /// In en, this message translates to:
  /// **'New playlist'**
  String get musicNewPlaylist;

  /// Confirm deleting playlists from this device
  ///
  /// In en, this message translates to:
  /// **'Delete {count} playlist(s)?'**
  String musicDeletePlaylistsTitle(int count);

  /// Confirm removing tracks from a playlist
  ///
  /// In en, this message translates to:
  /// **'Remove {count} song(s) from this playlist?'**
  String musicRemoveFromPlaylistTitle(int count);

  /// Now playing menu: open the current album
  ///
  /// In en, this message translates to:
  /// **'Go to album'**
  String get musicGoToAlbum;

  /// Now playing menu: open the track's folder
  ///
  /// In en, this message translates to:
  /// **'Go to folder'**
  String get musicGoToFolder;

  /// Mini bar action: open the list that supplied the queue
  ///
  /// In en, this message translates to:
  /// **'Back to list'**
  String get musicBackToList;

  /// Mini bar action: music library home
  ///
  /// In en, this message translates to:
  /// **'Music home'**
  String get musicLibraryHome;

  /// Mini bar action: search every indexed song
  ///
  /// In en, this message translates to:
  /// **'Search library'**
  String get musicGlobalSearch;

  /// Hint for music search
  ///
  /// In en, this message translates to:
  /// **'Search songs, artists, albums'**
  String get musicSearchHint;

  /// Skip to the previous track
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get musicPrevious;

  /// Skip to the next track
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get musicNext;

  /// Now playing: seek backward 10 seconds
  ///
  /// In en, this message translates to:
  /// **'Back 10 seconds'**
  String get musicSeekBack;

  /// Now playing: seek forward 10 seconds
  ///
  /// In en, this message translates to:
  /// **'Forward 10 seconds'**
  String get musicSeekForward;

  /// Heart the current song
  ///
  /// In en, this message translates to:
  /// **'Favorite'**
  String get musicFavorite;

  /// Remove the heart from the current song
  ///
  /// In en, this message translates to:
  /// **'Remove from favorites'**
  String get musicUnfavorite;

  /// Now playing screen title
  ///
  /// In en, this message translates to:
  /// **'Now playing'**
  String get musicNowPlaying;

  /// Stop playback and dismiss the queue
  ///
  /// In en, this message translates to:
  /// **'Close player'**
  String get musicClosePlayer;

  /// Snackbar when the queue fails to load
  ///
  /// In en, this message translates to:
  /// **'Could not start playback: {error}'**
  String playbackCouldNotStart(String error);

  /// Subtitle for an artist, album, or playlist count
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 song} other{{count} songs}}'**
  String musicTrackCount(num count);

  /// Most played row: times this track has been played, under the duration
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 play} other{{count} plays}}'**
  String musicPlayCount(int count);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
      'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
      'an issue with the localizations generation tool. Please file an issue '
      'on GitHub with a reproducible sample app and the gen-l10n configuration '
      'that was used.');
}
