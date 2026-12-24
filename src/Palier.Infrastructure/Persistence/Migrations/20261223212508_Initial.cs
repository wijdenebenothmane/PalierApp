using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Palier.Infrastructure.Persistence.Migrations;

/// <inheritdoc />
public partial class _20261223212508_Initial : Migration
{
    /// <inheritdoc />
    protected override void Up(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.EnsureSchema(
            name: "palier");

        migrationBuilder.CreateTable(
            name: "users",
            schema: "palier",
            columns: table => new
            {
                id = table.Column<Guid>(type: "uuid", nullable: false),
                email = table.Column<string>(type: "character varying(256)", maxLength: 256, nullable: false),
                password_hash = table.Column<string>(type: "character varying(100)", maxLength: 100, nullable: false),
                display_name = table.Column<string>(type: "character varying(100)", maxLength: 100, nullable: false),
                language = table.Column<string>(type: "character varying(5)", maxLength: 5, nullable: false),
                review_days = table.Column<int>(type: "integer", nullable: false),
                weekly_sessions_goal = table.Column<int>(type: "integer", nullable: false),
                notifications_enabled = table.Column<bool>(type: "boolean", nullable: false),
                notify_hour = table.Column<int>(type: "integer", nullable: false),
                time_zone = table.Column<string>(type: "character varying(64)", maxLength: 64, nullable: false),
                created_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: false),
                updated_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: true)
            },
            constraints: table =>
            {
                table.PrimaryKey("pk_users", x => x.id);
            });

        migrationBuilder.CreateTable(
            name: "api_keys",
            schema: "palier",
            columns: table => new
            {
                id = table.Column<Guid>(type: "uuid", nullable: false),
                user_id = table.Column<Guid>(type: "uuid", nullable: false),
                name = table.Column<string>(type: "character varying(60)", maxLength: 60, nullable: false),
                prefix = table.Column<string>(type: "character varying(16)", maxLength: 16, nullable: false),
                key_hash = table.Column<string>(type: "character varying(64)", maxLength: 64, nullable: false),
                expires_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: true),
                last_used_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: true),
                revoked_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: true),
                created_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: false),
                updated_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: true)
            },
            constraints: table =>
            {
                table.PrimaryKey("pk_api_keys", x => x.id);
                table.ForeignKey(
                    name: "fk_api_keys_users_user_id",
                    column: x => x.user_id,
                    principalSchema: "palier",
                    principalTable: "users",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateTable(
            name: "exercises",
            schema: "palier",
            columns: table => new
            {
                id = table.Column<Guid>(type: "uuid", nullable: false),
                owner_id = table.Column<Guid>(type: "uuid", nullable: true),
                slug = table.Column<string>(type: "character varying(60)", maxLength: 60, nullable: true),
                name_en = table.Column<string>(type: "character varying(80)", maxLength: 80, nullable: false),
                name_fr = table.Column<string>(type: "character varying(80)", maxLength: 80, nullable: false),
                muscle = table.Column<string>(type: "character varying(20)", maxLength: 20, nullable: false),
                secondary_muscles = table.Column<string[]>(type: "text[]", nullable: false),
                equipment = table.Column<string>(type: "character varying(20)", maxLength: 20, nullable: false),
                rep_min = table.Column<int>(type: "integer", nullable: false),
                rep_max = table.Column<int>(type: "integer", nullable: false),
                step_kg = table.Column<decimal>(type: "numeric(6,2)", precision: 6, scale: 2, nullable: false),
                aliases = table.Column<string[]>(type: "text[]", nullable: false),
                created_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: false),
                updated_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: true)
            },
            constraints: table =>
            {
                table.PrimaryKey("pk_exercises", x => x.id);
                table.ForeignKey(
                    name: "fk_exercises_users_owner_id",
                    column: x => x.owner_id,
                    principalSchema: "palier",
                    principalTable: "users",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateTable(
            name: "push_subscriptions",
            schema: "palier",
            columns: table => new
            {
                id = table.Column<Guid>(type: "uuid", nullable: false),
                user_id = table.Column<Guid>(type: "uuid", nullable: false),
                endpoint = table.Column<string>(type: "character varying(1000)", maxLength: 1000, nullable: false),
                p256dh = table.Column<string>(type: "character varying(200)", maxLength: 200, nullable: false),
                auth = table.Column<string>(type: "character varying(100)", maxLength: 100, nullable: false),
                created_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: false),
                updated_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: true)
            },
            constraints: table =>
            {
                table.PrimaryKey("pk_push_subscriptions", x => x.id);
                table.ForeignKey(
                    name: "fk_push_subscriptions_users_user_id",
                    column: x => x.user_id,
                    principalSchema: "palier",
                    principalTable: "users",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateTable(
            name: "refresh_tokens",
            schema: "palier",
            columns: table => new
            {
                id = table.Column<Guid>(type: "uuid", nullable: false),
                user_id = table.Column<Guid>(type: "uuid", nullable: false),
                token_hash = table.Column<string>(type: "character varying(64)", maxLength: 64, nullable: false),
                expires_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: false),
                revoked_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: true),
                created_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: false),
                updated_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: true)
            },
            constraints: table =>
            {
                table.PrimaryKey("pk_refresh_tokens", x => x.id);
                table.ForeignKey(
                    name: "fk_refresh_tokens_users_user_id",
                    column: x => x.user_id,
                    principalSchema: "palier",
                    principalTable: "users",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateTable(
            name: "workouts",
            schema: "palier",
            columns: table => new
            {
                id = table.Column<Guid>(type: "uuid", nullable: false),
                user_id = table.Column<Guid>(type: "uuid", nullable: false),
                date = table.Column<DateOnly>(type: "date", nullable: false),
                title = table.Column<string>(type: "character varying(80)", maxLength: 80, nullable: true),
                notes = table.Column<string>(type: "character varying(1000)", maxLength: 1000, nullable: true),
                source = table.Column<string>(type: "character varying(20)", maxLength: 20, nullable: false),
                created_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: false),
                updated_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: true)
            },
            constraints: table =>
            {
                table.PrimaryKey("pk_workouts", x => x.id);
                table.ForeignKey(
                    name: "fk_workouts_users_user_id",
                    column: x => x.user_id,
                    principalSchema: "palier",
                    principalTable: "users",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateTable(
            name: "user_exercises",
            schema: "palier",
            columns: table => new
            {
                id = table.Column<Guid>(type: "uuid", nullable: false),
                user_id = table.Column<Guid>(type: "uuid", nullable: false),
                exercise_id = table.Column<Guid>(type: "uuid", nullable: false),
                rep_min = table.Column<int>(type: "integer", nullable: true),
                rep_max = table.Column<int>(type: "integer", nullable: true),
                step_kg = table.Column<decimal>(type: "numeric(6,2)", precision: 6, scale: 2, nullable: true),
                review_days = table.Column<int>(type: "integer", nullable: true),
                aliases = table.Column<string[]>(type: "text[]", nullable: false),
                note = table.Column<string>(type: "character varying(300)", maxLength: 300, nullable: true),
                muted = table.Column<bool>(type: "boolean", nullable: false),
                snoozed_until = table.Column<DateOnly>(type: "date", nullable: true),
                last_notified_weight_kg = table.Column<decimal>(type: "numeric(6,2)", precision: 6, scale: 2, nullable: true),
                last_notified_on = table.Column<DateOnly>(type: "date", nullable: true),
                created_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: false),
                updated_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: true)
            },
            constraints: table =>
            {
                table.PrimaryKey("pk_user_exercises", x => x.id);
                table.ForeignKey(
                    name: "fk_user_exercises_exercises_exercise_id",
                    column: x => x.exercise_id,
                    principalSchema: "palier",
                    principalTable: "exercises",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
                table.ForeignKey(
                    name: "fk_user_exercises_users_user_id",
                    column: x => x.user_id,
                    principalSchema: "palier",
                    principalTable: "users",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateTable(
            name: "workout_exercises",
            schema: "palier",
            columns: table => new
            {
                id = table.Column<Guid>(type: "uuid", nullable: false),
                workout_id = table.Column<Guid>(type: "uuid", nullable: false),
                exercise_id = table.Column<Guid>(type: "uuid", nullable: false),
                position = table.Column<int>(type: "integer", nullable: false),
                note = table.Column<string>(type: "character varying(300)", maxLength: 300, nullable: true),
                created_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: false),
                updated_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: true)
            },
            constraints: table =>
            {
                table.PrimaryKey("pk_workout_exercises", x => x.id);
                table.ForeignKey(
                    name: "fk_workout_exercises_exercises_exercise_id",
                    column: x => x.exercise_id,
                    principalSchema: "palier",
                    principalTable: "exercises",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Restrict);
                table.ForeignKey(
                    name: "fk_workout_exercises_workouts_workout_id",
                    column: x => x.workout_id,
                    principalSchema: "palier",
                    principalTable: "workouts",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateTable(
            name: "workout_sets",
            schema: "palier",
            columns: table => new
            {
                id = table.Column<Guid>(type: "uuid", nullable: false),
                workout_exercise_id = table.Column<Guid>(type: "uuid", nullable: false),
                position = table.Column<int>(type: "integer", nullable: false),
                weight_kg = table.Column<decimal>(type: "numeric(6,2)", precision: 6, scale: 2, nullable: false),
                reps = table.Column<int>(type: "integer", nullable: false),
                rpe = table.Column<decimal>(type: "numeric(6,2)", precision: 6, scale: 2, nullable: true),
                is_warmup = table.Column<bool>(type: "boolean", nullable: false),
                is_assumed = table.Column<bool>(type: "boolean", nullable: false),
                created_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: false),
                updated_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: true)
            },
            constraints: table =>
            {
                table.PrimaryKey("pk_workout_sets", x => x.id);
                table.ForeignKey(
                    name: "fk_workout_sets_workout_exercises_workout_exercise_id",
                    column: x => x.workout_exercise_id,
                    principalSchema: "palier",
                    principalTable: "workout_exercises",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateIndex(
            name: "ix_api_keys_key_hash",
            schema: "palier",
            table: "api_keys",
            column: "key_hash",
            unique: true);

        migrationBuilder.CreateIndex(
            name: "ix_api_keys_user_id",
            schema: "palier",
            table: "api_keys",
            column: "user_id");

        migrationBuilder.CreateIndex(
            name: "ix_exercises_owner_id",
            schema: "palier",
            table: "exercises",
            column: "owner_id");

        migrationBuilder.CreateIndex(
            name: "ix_exercises_slug",
            schema: "palier",
            table: "exercises",
            column: "slug",
            unique: true);

        migrationBuilder.CreateIndex(
            name: "ix_push_subscriptions_endpoint",
            schema: "palier",
            table: "push_subscriptions",
            column: "endpoint",
            unique: true);

        migrationBuilder.CreateIndex(
            name: "ix_push_subscriptions_user_id",
            schema: "palier",
            table: "push_subscriptions",
            column: "user_id");

        migrationBuilder.CreateIndex(
            name: "ix_refresh_tokens_token_hash",
            schema: "palier",
            table: "refresh_tokens",
            column: "token_hash",
            unique: true);

        migrationBuilder.CreateIndex(
            name: "ix_refresh_tokens_user_id",
            schema: "palier",
            table: "refresh_tokens",
            column: "user_id");

        migrationBuilder.CreateIndex(
            name: "ix_user_exercises_exercise_id",
            schema: "palier",
            table: "user_exercises",
            column: "exercise_id");

        migrationBuilder.CreateIndex(
            name: "ix_user_exercises_user_id_exercise_id",
            schema: "palier",
            table: "user_exercises",
            columns: new[] { "user_id", "exercise_id" },
            unique: true);

        migrationBuilder.CreateIndex(
            name: "ix_users_email",
            schema: "palier",
            table: "users",
            column: "email",
            unique: true);

        migrationBuilder.CreateIndex(
            name: "ix_workout_exercises_exercise_id",
            schema: "palier",
            table: "workout_exercises",
            column: "exercise_id");

        migrationBuilder.CreateIndex(
            name: "ix_workout_exercises_workout_id",
            schema: "palier",
            table: "workout_exercises",
            column: "workout_id");

        migrationBuilder.CreateIndex(
            name: "ix_workout_sets_workout_exercise_id",
            schema: "palier",
            table: "workout_sets",
            column: "workout_exercise_id");

        migrationBuilder.CreateIndex(
            name: "ix_workouts_user_id_date",
            schema: "palier",
            table: "workouts",
            columns: new[] { "user_id", "date" },
            unique: true);
    }

    /// <inheritdoc />
    protected override void Down(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.DropTable(
            name: "api_keys",
            schema: "palier");

        migrationBuilder.DropTable(
            name: "push_subscriptions",
            schema: "palier");

        migrationBuilder.DropTable(
            name: "refresh_tokens",
            schema: "palier");

        migrationBuilder.DropTable(
            name: "user_exercises",
            schema: "palier");

        migrationBuilder.DropTable(
            name: "workout_sets",
            schema: "palier");

        migrationBuilder.DropTable(
            name: "workout_exercises",
            schema: "palier");

        migrationBuilder.DropTable(
            name: "exercises",
            schema: "palier");

        migrationBuilder.DropTable(
            name: "workouts",
            schema: "palier");

        migrationBuilder.DropTable(
            name: "users",
            schema: "palier");
    }
}
