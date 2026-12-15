# Persistence with Core Data (`Core/Persistence/`)

SwiftData is iOS 17, so storage is Core Data. Nothing outside `Core/` sees Core Data: the UI
gets domain structs through repository protocols.

## Does this repository store anything?
The plan says, per repository:

| Policy | Means | Use for |
|---|---|---|
| `network-only` (default) | no local store | most screens |
| `network-first` | fetch; save what came back; when `.offline`, return what's saved | lists people reopen often |
| `offline-first` | the store is the source of truth; sync pushes and pulls | apps that must work without a connection — a bigger design, plan it explicitly |

No policy in the plan → `network-only`, and ask under **Open questions** if a screen looks
like it needs more.

## The model file
`Core/Persistence/Model.xcdatamodeld/Model.xcdatamodel/contents` — a plain XML file Xcode
compiles into the app. Entities are named `<Name>Entity`; no code generation (we write the
classes, so they can be `nonisolated`).
```xml
<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<model type="com.apple.IDECoreDataModeler.DataModel" documentVersion="1.0" lastSavedToolsVersion="1" systemVersion="1" minimumToolsVersion="Automatic" sourceLanguage="Swift" userDefinedModelVersionIdentifier="">
    <entity name="FavoriteEntity" representedClassName="FavoriteEntity" syncable="YES">
        <attribute name="id" attributeType="UUID" usesScalarValueType="NO"/>
        <attribute name="title" attributeType="String"/>
        <attribute name="addedAt" attributeType="Date" usesScalarValueType="NO"/>
        <uniquenessConstraints>
            <uniquenessConstraint>
                <constraint value="id"/>
            </uniquenessConstraint>
        </uniquenessConstraints>
    </entity>
</model>
```
Check it compiles before building the app:
`xcrun momc Core/Persistence/Model.xcdatamodeld "$TMPDIR/momc-check"`.

## Entity classes and mapping (`Core/Persistence/Entities/`)
```swift
import CoreData

@objc(FavoriteEntity)
nonisolated final class FavoriteEntity: NSManagedObject {
    @NSManaged var id: UUID
    @NSManaged var title: String
    @NSManaged var addedAt: Date
}

nonisolated extension FavoriteEntity {
    static let entityName = "FavoriteEntity"

    static func request() -> NSFetchRequest<FavoriteEntity> {
        NSFetchRequest<FavoriteEntity>(entityName: entityName)
    }

    /// The row with this ID, or a new one.
    static func findOrInsert(id: UUID, in context: NSManagedObjectContext) throws -> FavoriteEntity {
        let request = request()
        request.predicate = NSPredicate(format: "id == %@", id as NSUUID)
        request.fetchLimit = 1
        if let existing = try context.fetch(request).first { return existing }
        guard let created = NSEntityDescription.insertNewObject(
            forEntityName: entityName, into: context
        ) as? FavoriteEntity else { throw RepositoryError.storage }
        created.id = id
        return created
    }

    func toDomain() -> Favorite {
        Favorite(id: id, title: title, addedAt: addedAt)
    }

    func update(from favorite: Favorite) {
        title = favorite.title
        addedAt = favorite.addedAt
    }
}
```

## The store (`Core/Persistence/CoreDataStore.swift`)
```swift
import CoreData

nonisolated enum StoreLocation: Sendable {
    /// The app's own container.
    case appDefault
    /// Shared with extensions (widgets…) through this App Group.
    case appGroup(String)
    /// Previews and tests.
    case inMemory
}

private nonisolated final class BundleToken {}

actor CoreDataStore {
    private let container: NSPersistentContainer
    private var loadTask: Task<Void, Error>?

    init(modelName: String = "Model", location: StoreLocation = .appDefault) throws {
        let bundle = Bundle(for: BundleToken.self)
        guard let url = bundle.url(forResource: modelName, withExtension: "momd"),
              let model = NSManagedObjectModel(contentsOf: url)
        else { throw RepositoryError.storage }

        container = NSPersistentContainer(name: modelName, managedObjectModel: model)
        let description = NSPersistentStoreDescription()
        switch location {
        case .appDefault:
            description.url = NSPersistentContainer.defaultDirectoryURL()
                .appendingPathComponent("\(modelName).sqlite")
        case .appGroup(let identifier):
            guard let directory = FileManager.default
                .containerURL(forSecurityApplicationGroupIdentifier: identifier)
            else { throw RepositoryError.storage }
            description.url = directory.appendingPathComponent("\(modelName).sqlite")
        case .inMemory:
            description.url = URL(fileURLWithPath: "/dev/null")
        }
        description.shouldMigrateStoreAutomatically = true
        description.shouldInferMappingModelAutomatically = true
        container.persistentStoreDescriptions = [description]
    }

    /// Runs `body` on a fresh background context; return domain values, never managed objects.
    func read<T: Sendable>(_ body: @escaping @Sendable (NSManagedObjectContext) throws -> T) async throws -> T {
        try await loadStores()
        let context = container.newBackgroundContext()
        do {
            return try await context.perform { try body(context) }
        } catch {
            throw Self.mapped(error)
        }
    }

    /// Runs `body` on a fresh background context and saves if anything changed.
    func write(_ body: @escaping @Sendable (NSManagedObjectContext) throws -> Void) async throws {
        try await loadStores()
        let context = container.newBackgroundContext()
        // Not the global `NSMergeByPropertyObjectTrumpMergePolicy` — Swift 6 rejects it.
        context.mergePolicy = NSMergePolicy(merge: .mergeByPropertyObjectTrumpMergePolicyType)
        do {
            try await context.perform {
                try body(context)
                if context.hasChanges { try context.save() }
            }
        } catch {
            throw Self.mapped(error)
        }
    }

    private func loadStores() async throws {
        if let loadTask { return try await loadTask.value }
        let container = self.container
        let task = Task {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                container.loadPersistentStores { _, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume()
                    }
                }
            }
        }
        loadTask = task
        do {
            try await task.value
        } catch {
            loadTask = nil
            throw RepositoryError.storage
        }
    }

    private static func mapped(_ error: any Error) -> any Error {
        if error is CancellationError || error is RepositoryError { return error }
        return RepositoryError.storage
    }
}
```
- One `CoreDataStore` per app, built in `App/AppDependencies.swift` (Handoff to
  swiftui-developer when it's new) and passed to the repositories that need it.
- Managed objects are created, read and changed **only inside** the `read` / `write` closure;
  convert to domain structs before returning.
- Widgets and other extensions read the same store with `.appGroup(id)`. The model and
  `Core/Persistence/` must be compiled into those targets — a Handoff to the main session.

## A `network-first` repository
```swift
import CoreData

nonisolated struct CachedFavoritesRepository: FavoritesRepository {
    private let remote: any FavoritesRepository
    private let store: CoreDataStore

    init(remote: any FavoritesRepository, store: CoreDataStore) {
        self.remote = remote
        self.store = store
    }

    func favorites() async throws -> [Favorite] {
        do {
            let items = try await remote.favorites()
            try await store.write { context in
                for item in items {
                    try FavoriteEntity.findOrInsert(id: item.id, in: context).update(from: item)
                }
            }
            return items
        } catch RepositoryError.offline {
            let cached = try await store.read { context in
                let request = FavoriteEntity.request()
                request.sortDescriptors = [NSSortDescriptor(key: "addedAt", ascending: false)]
                return try context.fetch(request).map { $0.toDomain() }
            }
            if cached.isEmpty { throw RepositoryError.offline }
            return cached
        }
    }

    func favorite(id: Favorite.ID) async throws -> Favorite {
        try await remote.favorite(id: id)
    }

    func add(title: String) async throws -> Favorite {
        let item = try await remote.add(title: title)
        try await store.write { context in
            try FavoriteEntity.findOrInsert(id: item.id, in: context).update(from: item)
        }
        return item
    }

    func remove(id: Favorite.ID) async throws {
        try await remote.remove(id: id)
        try await store.write { context in
            let request = FavoriteEntity.request()
            request.predicate = NSPredicate(format: "id == %@", id as NSUUID)
            for entity in try context.fetch(request) { context.delete(entity) }
        }
    }
}
```
It wraps the live repository, so `AppDependencies` builds
`CachedFavoritesRepository(remote: LiveFavoritesRepository(client: client), store: store)`.
Server deletions aren't mirrored by this simple version; if the plan needs that, replace the
saved set instead of upserting.

## Migrations
- Never edit a model version that has shipped. Add a version: copy
  `Model.xcdatamodel` to `Model 2.xcdatamodel` inside the `.xcdatamodeld`, change the copy, and
  set `Model.xcdatamodeld/.xccurrentversion` to it:
  ```xml
  <?xml version="1.0" encoding="UTF-8"?>
  <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
  <plist version="1.0"><dict><key>_XCCurrentVersionName</key><string>Model 2.xcdatamodel</string></dict></plist>
  ```
- Lightweight changes migrate automatically (the store has both flags on): adding an optional
  attribute or one with a default, adding an entity, renaming with `renamingIdentifier`.
  Anything else (changing a type, splitting an entity) needs a mapping model — stop and put it
  under **Open questions**.
- Has the app shipped yet? If not, editing version 1 is fine — say so in your report.
