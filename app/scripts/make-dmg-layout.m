// SPDX-License-Identifier: GPL-2.0-only
//
// Writes the .DS_Store that gives a mounted disk image its window size, background and icon positions.
// The usual way is to script Finder, which needs a permission dialog and does not work on build servers.
//
//   make-dmg-layout <volume> <background, relative to the volume> <width> <height> <icon size> [<file> <x> <y>]...
//
// Objective-C, because Finder still wants an old-style alias to the picture and Swift cannot create one.
//
// File format: a block allocator ("Bud1") that holds one B-tree ("DSDB"). Everything is big-endian and
// block addresses count from byte 4. The records of a disk image fit into a single leaf.

#import <CoreServices/CoreServices.h>
#import <Foundation/Foundation.h>

static void fail(NSString *message) {
    fprintf(stderr, "make-dmg-layout: %s\n", message.UTF8String);
    exit(1);
}

static void put32(NSMutableData *data, uint32_t value) {
    uint32_t big = CFSwapInt32HostToBig(value);
    [data appendBytes:&big length:4];
}

static void putBlob(NSMutableData *data, NSData *blob) {
    put32(data, (uint32_t)blob.length);
    [data appendData:blob];
}

/// One record: file name, four-letter property, four-letter type. The value follows.
static NSMutableData *record(NSString *file, const char *property, const char *type) {
    NSMutableData *data = [NSMutableData data];
    put32(data, (uint32_t)file.length);
    [data appendData:[file dataUsingEncoding:NSUTF16BigEndianStringEncoding]];
    [data appendBytes:property length:4];
    [data appendBytes:type length:4];
    return data;
}

static NSData *propertyList(NSDictionary *values) {
    return [NSPropertyListSerialization dataWithPropertyList:values format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil];
}

static NSData *aliasTo(NSString *path) {
    FSRef file;
    AliasHandle alias = NULL;
    if (FSPathMakeRef((const UInt8 *)path.fileSystemRepresentation, &file, NULL) != noErr) return nil;
    if (FSNewAlias(NULL, &file, &alias) != noErr || alias == NULL) return nil;
    NSData *data = [NSData dataWithBytes:*alias length:GetAliasSize(alias)];
    DisposeHandle((Handle)alias);
    return data;
}

static NSData *storeWithRecords(NSArray<NSData *> *records) {
    enum { superblockAddress = 32, rootAddress = 2048, leafAddress = 4096, leafSize = 4096 };

    NSMutableData *leaf = [NSMutableData data];
    put32(leaf, 0); // no child nodes
    put32(leaf, (uint32_t)records.count);
    for (NSData *item in records) [leaf appendData:item];
    if (leaf.length > leafSize) fail(@"too many records for one block");
    leaf.length = leafSize;

    NSMutableData *superblock = [NSMutableData data];
    for (NSNumber *value in @[@2, @0, @(records.count), @1, @4096]) put32(superblock, value.unsignedIntValue); // leaf block, height, records, nodes, page size

    // The low five bits of an address are the size of the block as a power of two.
    NSMutableData *root = [NSMutableData data];
    put32(root, 3);
    put32(root, 0);
    uint32_t addresses[256] = { rootAddress | 11, superblockAddress | 5, leafAddress | 12 };
    for (int i = 0; i < 256; i++) put32(root, addresses[i]);
    put32(root, 1);
    [root appendBytes:"\4DSDB" length:5];
    put32(root, 1);
    // Free blocks: one of every size, except where the three blocks above and the file header sit.
    for (uint32_t power = 0; power < 32; power++) {
        BOOL isFree = (power >= 6 && power <= 10) || (power >= 13 && power <= 30);
        put32(root, isFree ? 1 : 0);
        if (isFree) put32(root, 1u << power);
    }

    NSMutableData *file = [NSMutableData data];
    put32(file, 1);
    [file appendBytes:"Bud1" length:4];
    put32(file, rootAddress);
    put32(file, (uint32_t)root.length);
    put32(file, rootAddress);
    for (NSNumber *value in @[@0x100C, @0x87, @0x200B, @0]) put32(file, value.unsignedIntValue); // constant in files made by Finder
    file.length = 4 + leafAddress + leafSize;
    [file replaceBytesInRange:NSMakeRange(4 + superblockAddress, superblock.length) withBytes:superblock.bytes];
    [file replaceBytesInRange:NSMakeRange(4 + rootAddress, root.length) withBytes:root.bytes];
    [file replaceBytesInRange:NSMakeRange(4 + leafAddress, leafSize) withBytes:leaf.bytes];
    return file;
}

int main(void) {
    @autoreleasepool {
        NSArray<NSString *> *arguments = NSProcessInfo.processInfo.arguments;
        NSUInteger count = arguments.count;
        if (count < 9 || count % 3 != 0) fail(@"wrong number of arguments, see the top of the source file");
        NSString *volume = arguments[1];
        NSString *background = [volume stringByAppendingPathComponent:arguments[2]];

        NSData *alias = aliasTo(background);
        NSError *error = nil;
        NSData *bookmark = [[NSURL fileURLWithPath:background] bookmarkDataWithOptions:NSURLBookmarkCreationSuitableForBookmarkFile
                                                        includingResourceValuesForKeys:nil relativeToURL:nil error:&error];
        if (alias == nil || bookmark == nil) fail([NSString stringWithFormat:@"cannot refer to %@: %@", background, error]);

        NSDictionary *window = @{
            @"WindowBounds": [NSString stringWithFormat:@"{{200, 160}, {%@, %@}}", arguments[3], arguments[4]],
            @"ShowSidebar": @NO, @"ContainerShowSidebar": @NO, @"ShowToolbar": @NO, @"ShowStatusBar": @NO,
            @"ShowPathbar": @NO, @"ShowTabView": @NO, @"PreviewPaneVisibility": @NO, @"SidebarWidth": @180,
        };
        NSDictionary *icons = @{
            @"viewOptionsVersion": @1, @"arrangeBy": @"none", @"labelOnBottom": @YES, @"showIconPreview": @NO, @"showItemInfo": @NO,
            @"iconSize": @(arguments[5].doubleValue), @"textSize": @13.0, @"gridSpacing": @100.0, @"gridOffsetX": @0.0, @"gridOffsetY": @0.0,
            @"scrollPositionX": @0.0, @"scrollPositionY": @0.0,
            @"backgroundType": @2, @"backgroundImageAlias": alias,
            @"backgroundColorRed": @0.1, @"backgroundColorGreen": @0.09, @"backgroundColorBlue": @0.085,
        };

        // Records must be sorted by file name, then by property. "." is the folder itself.
        NSMutableArray<NSData *> *records = [NSMutableArray array];
        NSMutableData *item = record(@".", "bwsp", "blob");
        putBlob(item, propertyList(window));
        [records addObject:item];
        item = record(@".", "icvp", "blob");
        putBlob(item, propertyList(icons));
        [records addObject:item];
        item = record(@".", "pBBk", "blob");
        putBlob(item, bookmark);
        [records addObject:item];
        item = record(@".", "vSrn", "long");
        put32(item, 1);
        [records addObject:item];

        NSMutableDictionary<NSString *, NSData *> *positions = [NSMutableDictionary dictionary];
        for (NSUInteger i = 6; i < count; i += 3) {
            NSMutableData *place = [NSMutableData data];
            put32(place, (uint32_t)arguments[i + 1].intValue);
            put32(place, (uint32_t)arguments[i + 2].intValue);
            put32(place, 0xFFFFFFFF);
            put32(place, 0xFFFF0000);
            item = record(arguments[i], "Iloc", "blob");
            putBlob(item, place);
            positions[arguments[i]] = item;
        }
        for (NSString *file in [positions.allKeys sortedArrayUsingSelector:@selector(caseInsensitiveCompare:)]) [records addObject:positions[file]];

        NSString *store = [volume stringByAppendingPathComponent:@".DS_Store"];
        if (![storeWithRecords(records) writeToFile:store options:NSDataWritingAtomic error:&error]) fail(error.localizedDescription);
    }
    return 0;
}
