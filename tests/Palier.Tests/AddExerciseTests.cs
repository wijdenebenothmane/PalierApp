using Palier.Application.Catalog;
using Palier.Application.Dtos;
using Palier.Application.Exceptions;
using Palier.Application.Interfaces;
using Palier.Application.Localization;
using Palier.Application.Services;
using Palier.Application.Validators;
using Palier.Domain.Entities;
using Palier.Domain.Enums;

namespace Palier.Tests;

/// <summary>Adding an exercise or a machine that is not in the list, and only then.</summary>
public class AddExerciseTests
{
    private readonly Fakes _db = new();
    private readonly ExerciseService _exercises;
    private readonly FakePhotos _photos = new();
    private static CancellationToken Ct => TestContext.Current.CancellationToken;

    public AddExerciseTests()
    {
        Lang.Use("en");
        _exercises = new(_db, _db, _db, new(_db, _db, _db, _db, _db, _db), new Admins("boss@example.com, SAM@example.com"), _photos);
    }

    private Task<AddedExerciseDto> Add(CreateExerciseRequest r, bool evenIfSimilar = false) => _exercises.AddAsync(_db.Sam.Id, r, evenIfSimilar, Ct);

    [Fact]
    public async Task A_new_machine_is_kept_with_everything_said_about_it()
    {
        var r = await Add(new(" Pendulum squat ", Muscle.Quads, Equipment.Machine, 10, 15, null, [Muscle.Glutes, Muscle.Quads, Muscle.Glutes], ["the pendulum", " "], "Pad on 3"));

        Assert.True(r.Added);
        Assert.Equal("Pendulum squat", r.Exercise.Name);
        Assert.Equal([Muscle.Glutes], r.Exercise.SecondaryMuscles);
        Assert.Equal((10, 15, 5m, "Pad on 3", true, false), (r.Exercise.RepMin, r.Exercise.RepMax, r.Exercise.StepKg, r.Exercise.Note, r.Exercise.Shared, r.Exercise.Custom));
        // What the user calls it finds it.
        Assert.Equal(r.Exercise.Id, (await _exercises.FindAsync(_db.Sam.Id, "pendulum squat", Ct)).Id);
        Assert.Equal(r.Exercise.Id, (await _exercises.FindAsync(_db.Sam.Id, "the pendulum", Ct)).Id);
    }

    [Theory]
    [InlineData("Lat pull down", "Lat pulldown")]
    [InlineData("tirage vertical", "Lat pulldown")]
    [InlineData("Presse à cuisses", "Leg press")]
    [InlineData("long pull", "Seated cable row")]
    public async Task What_the_list_has_is_not_added_again(string name, string known)
    {
        foreach (var evenIfSimilar in new[] { false, true })
        {
            var r = await Add(new(name, Muscle.Back, Equipment.Machine), evenIfSimilar);
            Assert.Equal((false, known), (r.Added, r.Exercise.Name));
            Assert.Contains("already in the list", r.Message);
        }
        Assert.Equal(ExerciseCatalog.All.Count, _db.Exercises.Count);
    }

    [Fact]
    public async Task One_that_looks_like_another_is_added_once_the_user_says_it_is_different()
    {
        var request = new CreateExerciseRequest("Seated leg curl machine", Muscle.Hamstrings, Equipment.Machine);
        var asked = await Add(request);
        Assert.Equal((false, "Seated leg curl"), (asked.Added, asked.Exercise.Name));
        Assert.Contains("looks like", asked.Message);

        var r = await Add(request, evenIfSimilar: true);
        Assert.True(r.Added);
        Assert.Contains(r.Similar, s => s.Name == "Seated leg curl");
        // Each is still found under its own name, and a second call adds nothing.
        Assert.Equal(r.Exercise.Id, (await _exercises.FindAsync(_db.Sam.Id, "seated leg curl machine", Ct)).Id);
        Assert.Equal("Seated leg curl", (await _exercises.FindAsync(_db.Sam.Id, "seated leg curl", Ct)).Name);
        Assert.Equal((false, r.Exercise.Id), ((await Add(request, evenIfSimilar: true)) is var again ? (again.Added, again.Exercise.Id) : default));
    }

    [Fact]
    public async Task A_nickname_that_belongs_to_another_exercise_is_not_taken_over()
    {
        var r = await Add(new("Zorglub twister", Muscle.Abs, Equipment.Machine, Aliases: ["bench"]), evenIfSimilar: true);
        Assert.Equal((false, "Bench press"), (r.Added, r.Exercise.Name));
        Assert.Contains("\"bench\"", r.Message);
    }

    [Fact]
    public async Task What_an_admin_adds_is_everybodys_and_only_admins_touch_it()
    {
        var request = new CreateExerciseRequest("Pendulum squat", Muscle.Quads, Equipment.Machine, Aliases: ["the pendulum"], Note: "Pad on 3");
        await Assert.ThrowsAsync<ForbiddenException>(() => _exercises.AddAsync(_db.Alex.Id, request, false, Ct));
        await Assert.ThrowsAsync<ForbiddenException>(() => _exercises.CreateAsync(_db.Alex.Id, request, Ct));

        var id = (await Add(request)).Exercise.Id;
        var seen = await _exercises.FindAsync(_db.Alex.Id, "the pendulum", Ct);
        Assert.Equal((id, null, true), (seen.Id, seen.Note, seen.Shared));

        await Assert.ThrowsAsync<ForbiddenException>(() => _exercises.UpdateAsync(_db.Alex.Id, id, new(Name: "Mine"), Ct));
        await Assert.ThrowsAsync<ForbiddenException>(() => _exercises.RemoveAsync(_db.Alex.Id, id, Ct));
        await Assert.ThrowsAsync<ForbiddenException>(() => _exercises.KeepPictureAsync(_db.Alex.Id, id, new MemoryStream(Png), Ct));
        await Assert.ThrowsAsync<ForbiddenException>(() => _exercises.DropPictureAsync(_db.Alex.Id, id, Ct));
        // How somebody trains it is still up to them.
        Assert.Equal(10, (await _exercises.UpdateAsync(_db.Alex.Id, id, new(StepKg: 10), Ct)).StepKg);
        Assert.Equal(5, (await _exercises.FindAsync(_db.Sam.Id, "pendulum squat", Ct)).StepKg);
    }

    [Fact]
    public void Without_the_setting_nobody_is_admin()
    {
        foreach (var emails in new[] { null, "", " , ;" }) Assert.False(new Admins(emails).Include(_db.Sam));
        Assert.False(new Admins("sam@example.com").Include(new User { Email = "" }));
    }

    [Fact]
    public async Task One_that_logging_made_for_the_admin_becomes_everybodys_and_keeps_its_history()
    {
        var own = new Exercise { OwnerId = _db.Sam.Id, NameEn = "Pendulum squat", NameFr = "Pendulum squat", Muscle = Muscle.Back, Equipment = Equipment.Cable };
        var alexs = new Exercise { OwnerId = _db.Alex.Id, NameEn = "Pendulum squat", NameFr = "Pendulum squat" };
        _db.Exercises.AddRange([own, alexs]);
        var r = await Add(new("Pendulum squat", Muscle.Quads, Equipment.Machine));
        Assert.Equal((true, own.Id, true, Muscle.Quads), (r.Added, r.Exercise.Id, r.Exercise.Shared, r.Exercise.Muscle));
        Assert.Equal(_db.Alex.Id, alexs.OwnerId);
        Assert.False((await Add(new("Pendulum squat", Muscle.Quads, Equipment.Machine))).Added);
    }

    [Fact]
    public async Task Both_names_and_the_instructions_follow_the_language()
    {
        var known = ExerciseLibrary.Search("seated leg curl machine")[0];
        Assert.Equal("lever seated leg curl", known.Name);
        var r = await Add(new("Zorglub curl", Muscle.Hamstrings, Equipment.Machine, OtherName: "Flexion Zorglub", LibraryId: known.Id));
        Assert.Equal(("Zorglub curl", "Flexion Zorglub"), (r.Exercise.NameEn, r.Exercise.NameFr));

        Lang.Use("fr");
        var d = await _exercises.GetDetailAsync(_db.Alex.Id, r.Exercise.Id, Ct);
        Assert.Equal("Flexion Zorglub", d.Exercise.Name);
        Assert.Equal(known.Fr, d.HowTo);
        Assert.Equal(known.AnimationUrl, d.AnimationUrl);
        var renamed = await _exercises.UpdateAsync(_db.Sam.Id, r.Exercise.Id, new(Name: "Leg curl Zorglub", HowToFr: ["Asseyez-vous.", " "]), Ct);
        Assert.Equal(("Zorglub curl", "Leg curl Zorglub"), (renamed.NameEn, renamed.NameFr));
        Assert.Equal(["Asseyez-vous."], (await _exercises.GetDetailAsync(_db.Sam.Id, r.Exercise.Id, Ct)).HowTo);

        await Assert.ThrowsAsync<NotFoundException>(() => Add(new("Another thing", Muscle.Back, Equipment.Cable, LibraryId: "nope")));
    }

    [Fact]
    public async Task A_photo_is_kept_replaced_and_dropped()
    {
        var id = (await Add(new("Pendulum squat", Muscle.Quads, Equipment.Machine))).Exercise.Id;
        await Assert.ThrowsAsync<NotFoundException>(() => _exercises.GetPictureAsync(_db.Alex.Id, id, Ct));
        var first = (await _exercises.KeepPictureAsync(_db.Sam.Id, id, new MemoryStream(Png), Ct)).Picture;
        var second = (await _exercises.KeepPictureAsync(_db.Sam.Id, id, new MemoryStream([.. Png, 1]), Ct)).Picture;
        Assert.NotEqual(first, second);
        Assert.Equal([.. Png, 1], await _exercises.GetPictureAsync(_db.Alex.Id, id, Ct));

        foreach (var wrong in new byte[][] { [], [1, 2, 3], [0xFF, 0xD8, 0xFF, 0xE0, 0, 0, 0, 0, 0], [.. Png, .. new byte[ExerciseService.MaxPictureBytes]] })
            await Assert.ThrowsAsync<ValidationException>(() => _exercises.KeepPictureAsync(_db.Sam.Id, id, new MemoryStream(wrong), Ct));
        await Assert.ThrowsAsync<ValidationException>(() => _exercises.KeepPictureAsync(_db.Sam.Id, ExerciseCatalog.IdFor("bench-press"), new MemoryStream(Png), Ct));

        Assert.Null((await _exercises.DropPictureAsync(_db.Sam.Id, id, Ct)).Picture);
        await Assert.ThrowsAsync<NotFoundException>(() => _exercises.GetPictureAsync(_db.Sam.Id, id, Ct));
    }

    [Fact]
    public async Task A_free_photo_names_its_author_until_another_takes_its_place()
    {
        var id = (await Add(new("Pendulum squat", Muscle.Quads, Equipment.Machine))).Exercise.Id;
        await Assert.ThrowsAsync<ForbiddenException>(() => _exercises.SearchPhotosAsync(_db.Alex.Id, "pendulum", 4, Ct));
        await Assert.ThrowsAsync<ForbiddenException>(() => _exercises.UsePhotoAsync(_db.Alex.Id, id, _photos.Good.Id, Ct));
        // One has no preview, and one is no picture at all.
        Assert.Equal(_photos.Good, Assert.Single(await _exercises.SearchPhotosAsync(_db.Sam.Id, "pendulum", 4, Ct)).Photo);

        Assert.NotNull((await _exercises.UsePhotoAsync(_db.Sam.Id, id, _photos.Good.Id, Ct)).Picture);
        var d = await _exercises.GetDetailAsync(_db.Alex.Id, id, Ct);
        Assert.Equal(("Leg press, Ann, CC BY 2.0", "https://example.com/1"), (d.PictureCredit, d.PicturePage));
        await Assert.ThrowsAsync<NotFoundException>(() => _exercises.UsePhotoAsync(_db.Sam.Id, id, Guid.NewGuid(), Ct));

        await _exercises.KeepPictureAsync(_db.Sam.Id, id, new MemoryStream(Png), Ct);
        Assert.Null((await _exercises.GetDetailAsync(_db.Alex.Id, id, Ct)).PictureCredit);
    }

    private sealed class FakePhotos : IPhotoLibrary
    {
        public FreePhoto Good { get; } = new(Guid.NewGuid(), "Leg press", "Ann", "CC BY 2.0", "https://example.com/1");
        private readonly FreePhoto _none = new(Guid.NewGuid(), "a", null, "CC0", "https://example.com/2"), _wrong = new(Guid.NewGuid(), "b", null, "CC0", "https://example.com/3");
        public Task<IReadOnlyList<FreePhoto>> SearchAsync(string words, CancellationToken ct) => Task.FromResult<IReadOnlyList<FreePhoto>>([_none, _wrong, Good]);
        public Task<FreePhoto?> GetAsync(Guid id, CancellationToken ct) => Task.FromResult(id == Good.Id ? Good : null);
        public Task<byte[]?> PreviewAsync(Guid id, CancellationToken ct) =>
            Task.FromResult<byte[]?>(id == Good.Id ? [0xFF, 0xD8, 0xFF, 1] : id == _wrong.Id ? "<html>"u8.ToArray() : null);
    }

    [Fact]
    public async Task Anyone_can_add_a_machine_for_themselves()
    {
        var mine = await _exercises.AddOwnAsync(_db.Alex.Id, new(" Zorglub press ", Muscle.Quads, Equipment.Machine), Ct);
        Assert.Equal(("Zorglub press", true, false, 5m), (mine.Name, mine.Custom, mine.Shared, mine.StepKg));
        Assert.Equal(mine.Id, (await _exercises.AddOwnAsync(_db.Alex.Id, new("zorglub press", Muscle.Quads, Equipment.Machine), Ct)).Id);
        Assert.Equal(ExerciseCatalog.IdFor("bench-press"), (await _exercises.AddOwnAsync(_db.Alex.Id, new("Bench press", Muscle.Chest, Equipment.Barbell), Ct)).Id);
        Assert.DoesNotContain(await _exercises.ListAsync(_db.Sam.Id, null, Ct), e => e.Id == mine.Id);
    }

    [Fact]
    public async Task Only_what_nobody_logged_can_be_removed()
    {
        var id = (await Add(new("Pendulum squat", Muscle.Quads, Equipment.Machine))).Exercise.Id;
        _db.Logged.Add(id);
        await Assert.ThrowsAsync<ConflictException>(() => _exercises.RemoveAsync(_db.Sam.Id, id, Ct));
        _db.Logged.Clear();
        await _exercises.RemoveAsync(_db.Sam.Id, id, Ct);
        Assert.Equal(ExerciseCatalog.All.Count, _db.Exercises.Count);
        await Assert.ThrowsAsync<ValidationException>(() => _exercises.RemoveAsync(_db.Sam.Id, ExerciseCatalog.IdFor("bench-press"), Ct));
    }

    [Theory]
    [InlineData("hack squat", "hack squat")]
    [InlineData("leg extension machine", "lever leg extension")]
    [InlineData("incline chest press machine", "lever incline chest press")]
    [InlineData("Machine: T-Bar rows", "lever t bar row")]
    public void The_library_finds_what_a_photo_shows(string words, string name) =>
        Assert.Contains(ExerciseLibrary.Search(words), x => x.Name.Contains(name));

    [Fact]
    public void The_library_is_whole_and_says_nothing_when_nothing_fits()
    {
        Assert.Empty(ExerciseLibrary.Search("zorglub"));
        Assert.Empty(ExerciseLibrary.Search(" ?! "));
        var all = Enumerable.Range(1, 9999).Select(i => ExerciseLibrary.Find(i.ToString("D4"))).OfType<LibraryExercise>().ToList();
        Assert.Equal(1324, all.Count);
        Assert.All(all, x => Assert.True(new CreateExerciseRequestValidator().Validate(new CreateExerciseRequest("Any", Muscle.Back, Equipment.Cable, HowToEn: x.En, HowToFr: x.Fr)).IsValid && x.En.Length > 0 && x.Fr.Length > 0, x.Name));
    }

    private static readonly byte[] Png = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 7];

    [Theory]
    [InlineData(null, null, 8, 12)]
    [InlineData(15, null, 15, 15)]
    [InlineData(null, 6, 6, 6)]
    [InlineData(5, null, 5, 12)]
    public async Task A_rep_range_said_in_part_is_completed(int? min, int? max, int repMin, int repMax)
    {
        var r = await Add(new("Pendulum squat", Muscle.Quads, Equipment.Machine, min, max));
        Assert.Equal((repMin, repMax), (r.Exercise.RepMin, r.Exercise.RepMax));
    }

    [Fact]
    public async Task A_rep_range_upside_down_is_refused() =>
        await Assert.ThrowsAsync<ValidationException>(() => Add(new("Pendulum squat", Muscle.Quads, Equipment.Machine, 12, 8)));

    [Fact]
    public async Task Only_an_added_exercise_can_change_name_and_muscles()
    {
        var added = (await Add(new("Pendulum", Muscle.Back, Equipment.Cable, SecondaryMuscles: [Muscle.Quads]))).Exercise;
        var fixedOne = await _exercises.UpdateAsync(_db.Sam.Id, added.Id, new(Name: "Pendulum squat", Muscle: Muscle.Quads, Equipment: Equipment.Machine), Ct);
        Assert.Equal(("Pendulum squat", Muscle.Quads, Equipment.Machine), (fixedOne.Name, fixedOne.Muscle, fixedOne.Equipment));
        Assert.Empty(fixedOne.SecondaryMuscles);

        var bench = ExerciseCatalog.IdFor("bench-press");
        await Assert.ThrowsAsync<ValidationException>(() => _exercises.UpdateAsync(_db.Sam.Id, bench, new(Muscle: Muscle.Back), Ct));
        Assert.Equal(5m, (await _exercises.UpdateAsync(_db.Sam.Id, bench, new(StepKg: 5), Ct)).StepKg);
    }

    [Theory]
    [InlineData("", false)]
    [InlineData("???", false)]
    [InlineData("جهاز الصدر", false)]
    [InlineData("Machine n°12", true)]
    public void A_name_must_be_one_that_can_be_found_again(string name, bool valid) =>
        Assert.Equal(valid, new CreateExerciseRequestValidator().Validate(new CreateExerciseRequest(name, Muscle.Chest, Equipment.Machine)).IsValid);

    private sealed class Fakes : TimeProvider, IUserRepository, IExerciseRepository, IWorkoutRepository, IPlanRepository, ICardioRepository, IUnitOfWork
    {
        public User Sam { get; } = new() { Email = "sam@example.com" };
        public User Alex { get; } = new() { Email = "alex@example.com" };
        public List<Exercise> Exercises { get; } = [.. ExerciseCatalog.All];
        public HashSet<Guid> Logged { get; } = [];
        private readonly List<UserExercise> _settings = [];
        private readonly List<ExercisePicture> _pictures = [];

        public Task<bool> IsUsedAsync(Guid exerciseId, CancellationToken ct) => Task.FromResult(Logged.Contains(exerciseId));
        public Task<ExercisePicture?> GetPictureAsync(Guid exerciseId, CancellationToken ct) => Task.FromResult(_pictures.FirstOrDefault(p => p.ExerciseId == exerciseId));
        public void Add(ExercisePicture picture) => _pictures.Add(picture);
        public void Remove(ExercisePicture picture) => _pictures.Remove(picture);

        Task<User?> IUserRepository.GetAsync(Guid id, CancellationToken ct) => Task.FromResult(new[] { Sam, Alex }.FirstOrDefault(u => u.Id == id));
        public void Add(User user) => throw new NotSupportedException();
        public Task<User?> GetByEmailAsync(string email, CancellationToken ct) => throw new NotSupportedException();
        public Task<bool> EmailExistsAsync(string email, CancellationToken ct) => throw new NotSupportedException();
        public Task<List<User>> ListForRemindersAsync(CancellationToken ct) => throw new NotSupportedException();

        public void Add(Exercise exercise) => Exercises.Add(exercise);
        public void Remove(Exercise exercise) => Exercises.Remove(exercise);
        public Task<List<Exercise>> ListVisibleAsync(Guid userId, CancellationToken ct) =>
            Task.FromResult(Exercises.Where(e => e.OwnerId is null || e.OwnerId == userId).ToList());
        public Task<List<UserExercise>> ListSettingsAsync(Guid userId, CancellationToken ct) => Task.FromResult(_settings.Where(s => s.UserId == userId).ToList());
        public void Add(UserExercise settings) => _settings.Add(settings);
        public void Remove(UserExercise settings) => _settings.Remove(settings);

        public Task<List<HistoryRow>> HistoryAsync(Guid userId, Guid? exerciseId, CancellationToken ct) => Task.FromResult(new List<HistoryRow>());
        public void Add(Workout workout) => throw new NotSupportedException();
        public void Remove(Workout workout) => throw new NotSupportedException();
        Task<Workout?> IWorkoutRepository.GetAsync(Guid userId, DateOnly date, CancellationToken ct) => throw new NotSupportedException();
        public Task<List<Workout>> ListAsync(Guid userId, DateOnly from, DateOnly to, CancellationToken ct) => throw new NotSupportedException();
        public Task<Workout?> GetLastAsync(Guid userId, DateOnly until, CancellationToken ct) => throw new NotSupportedException();
        public Task<List<Workout>> ListContainingAsync(Guid userId, Guid exerciseId, CancellationToken ct) => throw new NotSupportedException();

        public void Add(Plan plan) => throw new NotSupportedException();
        public void Remove(Plan plan) => throw new NotSupportedException();
        Task<Plan?> IPlanRepository.GetAsync(Guid userId, CancellationToken ct) => Task.FromResult<Plan?>(null);

        public List<CardioEntry> CardioDone { get; } = [];
        public void Add(CardioEntry entry) => CardioDone.Add(entry);
        public void Remove(CardioEntry entry) => CardioDone.Remove(entry);
        Task<CardioEntry?> ICardioRepository.GetAsync(Guid id, CancellationToken ct) => Task.FromResult(CardioDone.FirstOrDefault(e => e.Id == id));
        public Task<List<CardioEntry>> ListAsync(Guid userId, CancellationToken ct) => Task.FromResult(CardioDone.Where(e => e.UserId == userId).ToList());

        public Task<int> SaveChangesAsync(CancellationToken ct = default) => Task.FromResult(0);
    }
}
