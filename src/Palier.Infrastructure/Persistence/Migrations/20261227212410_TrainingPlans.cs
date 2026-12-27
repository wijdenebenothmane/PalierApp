using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Palier.Infrastructure.Persistence.Migrations;

/// <inheritdoc />
public partial class _20261227212410_TrainingPlans : Migration
{
    /// <inheritdoc />
    protected override void Up(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.AddColumn<int>(
            name: "plan_set",
            schema: "palier",
            table: "workout_sets",
            type: "integer",
            nullable: true);

        migrationBuilder.CreateTable(
            name: "plans",
            schema: "palier",
            columns: table => new
            {
                id = table.Column<Guid>(type: "uuid", nullable: false),
                user_id = table.Column<Guid>(type: "uuid", nullable: false),
                routine = table.Column<string>(type: "character varying(30)", maxLength: 30, nullable: false),
                starts_on = table.Column<DateOnly>(type: "date", nullable: false),
                weeks = table.Column<int>(type: "integer", nullable: false),
                step_weeks = table.Column<int>(type: "integer", nullable: false),
                sets = table.Column<int>(type: "integer", nullable: false),
                reps = table.Column<int>(type: "integer", nullable: false),
                rest_seconds = table.Column<int>(type: "integer", nullable: false),
                rep_pause_seconds = table.Column<int>(type: "integer", nullable: false),
                ramp = table.Column<bool>(type: "boolean", nullable: false),
                level = table.Column<string>(type: "character varying(20)", maxLength: 20, nullable: false),
                body_weight_kg = table.Column<decimal>(type: "numeric(6,2)", precision: 6, scale: 2, nullable: false),
                created_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: false),
                updated_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: true)
            },
            constraints: table =>
            {
                table.PrimaryKey("pk_plans", x => x.id);
                table.ForeignKey(
                    name: "fk_plans_users_user_id",
                    column: x => x.user_id,
                    principalSchema: "palier",
                    principalTable: "users",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateTable(
            name: "plan_days",
            schema: "palier",
            columns: table => new
            {
                id = table.Column<Guid>(type: "uuid", nullable: false),
                plan_id = table.Column<Guid>(type: "uuid", nullable: false),
                weekday = table.Column<int>(type: "integer", nullable: false),
                focus = table.Column<string>(type: "character varying(20)", maxLength: 20, nullable: false),
                muscles = table.Column<string[]>(type: "text[]", nullable: false),
                created_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: false),
                updated_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: true)
            },
            constraints: table =>
            {
                table.PrimaryKey("pk_plan_days", x => x.id);
                table.ForeignKey(
                    name: "fk_plan_days_plans_plan_id",
                    column: x => x.plan_id,
                    principalSchema: "palier",
                    principalTable: "plans",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateTable(
            name: "plan_exercises",
            schema: "palier",
            columns: table => new
            {
                id = table.Column<Guid>(type: "uuid", nullable: false),
                plan_day_id = table.Column<Guid>(type: "uuid", nullable: false),
                exercise_id = table.Column<Guid>(type: "uuid", nullable: false),
                position = table.Column<int>(type: "integer", nullable: false),
                weights_kg = table.Column<decimal[]>(type: "numeric[]", nullable: false),
                reps = table.Column<int>(type: "integer", nullable: false),
                step_kg = table.Column<decimal>(type: "numeric(6,2)", precision: 6, scale: 2, nullable: false),
                from = table.Column<DateOnly>(type: "date", nullable: false),
                until = table.Column<DateOnly>(type: "date", nullable: true),
                created_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: false),
                updated_at = table.Column<DateTime>(type: "timestamp with time zone", nullable: true)
            },
            constraints: table =>
            {
                table.PrimaryKey("pk_plan_exercises", x => x.id);
                table.ForeignKey(
                    name: "fk_plan_exercises_exercises_exercise_id",
                    column: x => x.exercise_id,
                    principalSchema: "palier",
                    principalTable: "exercises",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Restrict);
                table.ForeignKey(
                    name: "fk_plan_exercises_plan_days_plan_day_id",
                    column: x => x.plan_day_id,
                    principalSchema: "palier",
                    principalTable: "plan_days",
                    principalColumn: "id",
                    onDelete: ReferentialAction.Cascade);
            });

        migrationBuilder.CreateIndex(
            name: "ix_plan_days_plan_id_weekday",
            schema: "palier",
            table: "plan_days",
            columns: new[] { "plan_id", "weekday" },
            unique: true);

        migrationBuilder.CreateIndex(
            name: "ix_plan_exercises_exercise_id",
            schema: "palier",
            table: "plan_exercises",
            column: "exercise_id");

        migrationBuilder.CreateIndex(
            name: "ix_plan_exercises_plan_day_id",
            schema: "palier",
            table: "plan_exercises",
            column: "plan_day_id");

        migrationBuilder.CreateIndex(
            name: "ix_plans_user_id",
            schema: "palier",
            table: "plans",
            column: "user_id",
            unique: true);
    }

    /// <inheritdoc />
    protected override void Down(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.DropTable(
            name: "plan_exercises",
            schema: "palier");

        migrationBuilder.DropTable(
            name: "plan_days",
            schema: "palier");

        migrationBuilder.DropTable(
            name: "plans",
            schema: "palier");

        migrationBuilder.DropColumn(
            name: "plan_set",
            schema: "palier",
            table: "workout_sets");
    }
}
